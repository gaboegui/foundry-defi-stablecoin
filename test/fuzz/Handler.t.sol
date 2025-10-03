// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import { Test } from "forge-std/Test.sol";
import { StdInvariant } from "forge-std/StdInvariant.sol";
import { DSCEngine } from "../../src/DSCEngine.sol";
import { DescentralizedStableCoin } from "../../src/DescentralizedStableCoin.sol";
import { HelperConfig } from "../../script/HelperConfig.s.sol";
import { DeployDSC } from "../../script/DeployDSC.s.sol";
//import { ERC20Mock } from "@openzeppelin/contracts/mocks/token/ERC20Mock.sol"; 
import { ERC20Mock } from "../mocks/ERC20Mock.sol";
import { MockV3Aggregator } from "../mocks/MockV3Aggregator.sol";
import { console } from "forge-std/console.sol";

contract Handler is  Test {

    DSCEngine dscEngine;
    DescentralizedStableCoin dsc;
    HelperConfig helperConfig;
    
    ERC20Mock weth;
    ERC20Mock wbtc;
    MockV3Aggregator ethUsdPriceFeed;

    uint256 MAX_DEPOSIT_SIZE = type(uint96).max;

    address[] public usersWithCollateralDeposited;

    //ghost variables: to track execution of functions
    uint256 public timesMintIsCalled;
    uint256 public timesRedeemIsCalled;

    constructor (DSCEngine _dscEngine, DescentralizedStableCoin _dsc) {
        dscEngine = _dscEngine;
        dsc = _dsc;

        address[] memory collateralAllowedContracts = dscEngine.getCollateralTokens();
        weth =  ERC20Mock(collateralAllowedContracts[0]);
        wbtc =  ERC20Mock(collateralAllowedContracts[1]);

        ethUsdPriceFeed = MockV3Aggregator(dscEngine.getCollateralTokenPriceFeed(address(weth)));
    }   

    function depositCollateral(uint256 collateralSeed, uint256 amountCollateral) public {
        ERC20Mock tokenCollateral = _getTokenCollateralSeed(collateralSeed); // receives only wbtc or weth
        //avoid zero and overflow and still will be random amount
        amountCollateral = bound (amountCollateral,1,MAX_DEPOSIT_SIZE);
        
        vm.startPrank(msg.sender);
        tokenCollateral.mint(msg.sender, amountCollateral); // mints the amount of collateral
        tokenCollateral.approve(address(dscEngine), amountCollateral); // avoid the reverts due Unathorized access
        dscEngine.depositCollateral(address(tokenCollateral), amountCollateral);
        vm.stopPrank();
        usersWithCollateralDeposited.push(msg.sender); // could allow duplicates
    }

    // dont call redeemCollateral, unless there is collateral to redeem.
    function redeemCollateral(uint256 collateralSeed, uint256 amountCollateral) public {
        ERC20Mock tokenCollateral = _getTokenCollateralSeed(collateralSeed); // receives only wbtc or weth
        // this test only allow to redeem to total of collateral deposited
        uint256 maxAmountCollateral = dscEngine.getCollateralBalanceOfUser(msg.sender, address(tokenCollateral)); // get the total
        // we can set to MAX_DEPOSIT_SIZE with fail_on_reverted = false to test if the User can redeem more than deposited
        amountCollateral = bound (amountCollateral,0,maxAmountCollateral);
        if(amountCollateral == 0){
            return; // this forces to skip this test pass
        }
        vm.prank(msg.sender);
        dscEngine.redeemCollateral(address(tokenCollateral), amountCollateral);
        timesRedeemIsCalled++;
    }

    /**
     * this function breaks the Protocol because the price fluctuates from 4000e8 -> small number
     * the health factor is for 200% to 110% price variations, otherwise it collapses
     *  
    function updateCollateralPrice(uint128  newPrice,  uint256 collateralSeed) public {
        int256 intNewPrice = int256(uint256(newPrice));
        ERC20Mock collateral = _getTokenCollateralSeed(collateralSeed);
        MockV3Aggregator priceFeed = MockV3Aggregator(dscEngine.getCollateralTokenPriceFeed(address(collateral)));

        priceFeed.updateAnswer(intNewPrice);
    }
    */

    function mintDsc(uint256 amountDSCToMint, uint256 addressUserSeed ) public {
        
        if (usersWithCollateralDeposited.length ==0){
            return; // avoid zero division on verifiedAddress calculation
        }
        // we realize that msg.sender was random so Mint was never called, so now we will
        // obtain only users with collateral deposited 
        address verifiedAddress= usersWithCollateralDeposited[addressUserSeed % usersWithCollateralDeposited.length];
        
        (uint256 totalDSCMinted, uint256 totalCollateralValueinUsd) = dscEngine.getUserAccountValueInfo(verifiedAddress);
        // should be always positive because we have at least 200% of collateral vs dsc
        int256 maxDscToMint = (int256(totalCollateralValueinUsd) /2 ) - int256(totalDSCMinted);
        if (maxDscToMint < 0){
            return; // skip this test pass
        }
        amountDSCToMint = bound (amountDSCToMint,0,uint256(maxDscToMint));
        if (amountDSCToMint == 0){
            return; // skip this test pass
        }
        vm.startPrank(verifiedAddress);
        dscEngine.mintOurDSC(amountDSCToMint);
        vm.stopPrank();
        timesMintIsCalled++;
    }

    /// Helper Functions
    //In any random seed this will return only valid token addresses for collateral.
    function _getTokenCollateralSeed(uint256 collateralSeed) private view returns (ERC20Mock) {
        if(collateralSeed %2 == 0){
            return weth;
        }else {
            return wbtc;
        }

    }

    



}