// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {Test, console} from "forge-std/Test.sol";
import {DeployDSC} from "../../script/DeployDSC.s.sol";
import { HelperConfig } from "../../script/HelperConfig.s.sol";
import { ERC20Mock } from "../mocks/ERC20Mock.sol";
import { DescentralizedStableCoin } from "../../src/DescentralizedStableCoin.sol";
import { DSCEngine } from "../../src/DSCEngine.sol";


contract DSCEngineTest is Test {
    HelperConfig helperConfig;
    DescentralizedStableCoin dscToken;
    DSCEngine dscEngine;

    address public ethUsdPriceFeed;
    address public btcUsdPriceFeed;
    address public wEth;
    address public wBtc;
    uint256 public deployerKey;
    // the allowed collateral tokens
    address[] public tokenAddresses;
    address[] public priceFeedAddresses;

    address public USER = makeAddr("user");
    uint256 public constant AMOUNT_COLLATERAL = 1 ether; 
    uint256 public constant STARTING_ERC20_BALANCE = 10 ether;


    function setUp() public {
        DeployDSC deployer = new DeployDSC();
        (dscToken, dscEngine, helperConfig ) = deployer.run();
        (ethUsdPriceFeed, btcUsdPriceFeed, wEth, wBtc, deployerKey) = helperConfig.activeNetworkConfig();

        // creates mock ETH ant mint 10 ETH to user
        ERC20Mock(wEth).mint(USER,STARTING_ERC20_BALANCE);
        
    }

    function testGetUsdValue() public{
        uint256 ethAmount = 2 ether;
        uint256 expectedValue = 8000e18;
        uint256 actualValue = dscEngine.getUsdValue(wEth, ethAmount);
        
        assertEq(expectedValue, actualValue);
    }

    function testGetTokenAmountFromUsd() public{
        uint256 usdAmount =  100 ether;
        // 4000 USD/ETH  ->  100 / 4000 = 0.0025 ETH
        uint256 expectedWethAmount = 0.025 ether;
        uint256 actualWethAmount = dscEngine.getTokenAmountFromUsd(wEth, usdAmount);
        
        assertEq(expectedWethAmount, actualWethAmount);
    }

    // COLLATERAL TESTS
    function testRevertsIfCollateralZero() public {
        vm.startPrank(USER);
        ERC20Mock(wEth).approve(address(dscEngine), AMOUNT_COLLATERAL);

        vm.expectRevert(DSCEngine.DSCEngine__MustBeGreaterThanZeroAmount.selector);
        dscEngine.depositCollateral(wEth, 0);
        vm.stopPrank();
    }

    function testRevertsIfTokenNotAllowed() public {
        ERC20Mock randomToken = new ERC20Mock("RANDOM", "RANDOM", USER,AMOUNT_COLLATERAL);
        vm.startPrank(USER);
        //due DSCEngine__TokenNotAllowed receives a parameter you must use abi.encodeWithSelector
        vm.expectRevert(abi.encodeWithSelector(DSCEngine.DSCEngine__TokenNotAllowed.selector, address(randomToken)));
        dscEngine.depositCollateral(address(randomToken), AMOUNT_COLLATERAL);
        vm.stopPrank();
    }

    modifier depositedCollateral () {
        vm.startPrank(USER);
        // approves the TX be spent by DSCEngine
        ERC20Mock(wEth).approve(address(dscEngine),AMOUNT_COLLATERAL);
        dscEngine.depositCollateral(wEth, AMOUNT_COLLATERAL);
        vm.stopPrank();
        _;
    }

    function testDepositCollateralAndGetAccountInfo() public depositedCollateral {
        (uint256 totalDSCMinted, uint256 totalCollateralValueInUsd) = dscEngine.getUserAccountValueInfo(USER);
        uint256 expectedCollateral = dscEngine.getTokenAmountFromUsd(wEth, totalCollateralValueInUsd);

        assertEq(0, totalDSCMinted);
        assertEq(AMOUNT_COLLATERAL, expectedCollateral);
    }
    
    function testRevertsIfTokenLenghtsDontMatch() public {
        tokenAddresses.push(wEth);
        tokenAddresses.push(wBtc);
        priceFeedAddresses.push(ethUsdPriceFeed);

        vm.expectRevert(DSCEngine.DSCEngine__TokenAddressesAndPriceFeedAddressesAmountsDontMatch.selector);
        new DSCEngine(tokenAddresses, priceFeedAddresses, address(dscToken));
    }
}