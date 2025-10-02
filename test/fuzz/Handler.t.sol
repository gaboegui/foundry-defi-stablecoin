// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import { Test, console } from "forge-std/Test.sol";
import { StdInvariant } from "forge-std/StdInvariant.sol";
import { DSCEngine } from "../../src/DSCEngine.sol";
import { DescentralizedStableCoin } from "../../src/DescentralizedStableCoin.sol";
import { HelperConfig } from "../../script/HelperConfig.s.sol";
import { DeployDSC } from "../../script/DeployDSC.s.sol";
//import { ERC20Mock } from "@openzeppelin/contracts/mocks/token/ERC20Mock.sol"; 
import { ERC20Mock } from "../mocks/ERC20Mock.sol";

contract Handler is  Test {

    DSCEngine dscEngine;
    DescentralizedStableCoin dsc;
    HelperConfig helperConfig;
    
    address public ethUsdPriceFeed;
    address public btcUsdPriceFeed;
    ERC20Mock weth;
    ERC20Mock wbtc;

    uint256 MAX_DEPOSIT_SIZE = type(uint96).max;

    constructor (DSCEngine _dscEngine, DescentralizedStableCoin _dsc) {
        dscEngine = _dscEngine;
        dsc = _dsc;

        address[] memory collateralAllowedContracts = dscEngine.getCollateralTokens();
        weth =  ERC20Mock(collateralAllowedContracts[0]);
        wbtc =  ERC20Mock(collateralAllowedContracts[1]);
    }

    // dont call redeemCollateral, unless there is collateral to redeem.
    function depositCollateral(uint256 collateralSeed, uint256 amountCollateral) public {
        ERC20Mock tokenCollateral = _getTokenCollateralSeed(collateralSeed); // receives only wbtc or weth
        //avoid zero and overflow and still will be random amount
        amountCollateral = bound (amountCollateral,1,MAX_DEPOSIT_SIZE);
        
        vm.startPrank(msg.sender);
        tokenCollateral.mint(msg.sender, amountCollateral); // mints the amount of collateral
        tokenCollateral.approve(address(dscEngine), amountCollateral); // avoid the reverts due Unathorized access
        dscEngine.depositCollateral(address(tokenCollateral), amountCollateral);
        vm.stopPrank();
    }

    //In any random seed this will return only valid token addresses for collateral.
    function _getTokenCollateralSeed(uint256 collateralSeed) private view returns (ERC20Mock) {
        if(collateralSeed %2 == 0){
            return weth;
        }else {
            return wbtc;
        }

    }

    



}