// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import { Test, console } from "forge-std/Test.sol";
import { DeployDSC } from "../../script/DeployDSC.s.sol";
import { HelperConfig } from "../../script/HelperConfig.s.sol";
import { ERC20Mock } from "../mocks/ERC20Mock.sol";
import { MockV3Aggregator } from "../mocks/MockV3Aggregator.sol";
import { DescentralizedStableCoin } from "../../src/DescentralizedStableCoin.sol";
import { DSCEngine } from "../../src/DSCEngine.sol";


contract DSCEngineTest is Test {
    HelperConfig helperConfig;
    DescentralizedStableCoin dscToken;
    DSCEngine dscEngine;

    address public wethUsdPriceFeed;
    address public wbtcUsdPriceFeed;
    address public wEth;
    address public wBtc;
    uint256 public deployerKey;
    // the allowed collateral tokens
    address[] public tokenAddresses;
    address[] public priceFeedAddresses;

    address public USER = makeAddr("user");
    address public LIQUIDATOR = makeAddr("liquidator");
    uint256 public constant AMOUNT_COLLATERAL = 10 ether; // 10 ETH
    uint256 public constant STARTING_ERC20_BALANCE = 100 ether;
    uint256 public constant AMOUNT_MINTED_DSC = 100 ether; // 100 usd 


    function setUp() public {
        DeployDSC deployer = new DeployDSC();
        (dscToken, dscEngine, helperConfig ) = deployer.run();
        (wethUsdPriceFeed, wbtcUsdPriceFeed, wEth, wBtc, deployerKey) = helperConfig.activeNetworkConfig();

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
        uint256 usdAmount =  AMOUNT_MINTED_DSC;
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
        priceFeedAddresses.push(wethUsdPriceFeed);

        vm.expectRevert(DSCEngine.DSCEngine__TokenAddressesAndPriceFeedAddressesAmountsDontMatch.selector);
        new DSCEngine(tokenAddresses, priceFeedAddresses, address(dscToken));
    }

    // MINT DSC TESTS
    modifier mintedDSC() {
        vm.startPrank(USER);
        ERC20Mock(wEth).approve(address(dscEngine), AMOUNT_COLLATERAL);
        dscEngine.depositCollateralAndMintDSC(wEth, AMOUNT_COLLATERAL, AMOUNT_MINTED_DSC);
        vm.stopPrank();
        _;
    }

    function testMintDSC() public depositedCollateral {
        vm.startPrank(USER);
        dscEngine.mintOurDSC(AMOUNT_MINTED_DSC);
        vm.stopPrank();

        (uint256 totalDSCMinted, ) = dscEngine.getUserAccountValueInfo(USER);
        assertEq(AMOUNT_MINTED_DSC, totalDSCMinted);
    }

    function testRevertsIfMintAmountIsZero() public {
        vm.startPrank(USER);
        vm.expectRevert(DSCEngine.DSCEngine__MustBeGreaterThanZeroAmount.selector);
        dscEngine.mintOurDSC(0);
        vm.stopPrank();
    }

    function testRevertsIfMintedDscBreaksHealthFactor() public {
        (, int256 price,,,) = MockV3Aggregator(wethUsdPriceFeed).latestRoundData();
        uint256 amountToMint = (AMOUNT_COLLATERAL * (uint256(price) * dscEngine.getAdditionalFeedPrecision())) / dscEngine.getPrecision();
        vm.startPrank(USER);
        ERC20Mock(wEth).approve(address(dscEngine), AMOUNT_COLLATERAL);

        uint256 expectedHealthFactor =
            dscEngine.calculateHealthFactor(amountToMint, dscEngine.getUsdValue(wEth, AMOUNT_COLLATERAL));
        console.log("amountToMint: , expectedHealthFactor:  ", amountToMint, expectedHealthFactor);
        vm.expectRevert(abi.encodeWithSelector(DSCEngine.DSCEngine__UserBrokeHealthFactor.selector, address(USER), expectedHealthFactor));
        dscEngine.depositCollateralAndMintDSC(wEth, AMOUNT_COLLATERAL, amountToMint);
        vm.stopPrank();
    }

    // BURN DSC TESTS
    function testBurnDSC() public mintedDSC {
        vm.startPrank(USER);
        dscToken.approve(address(dscEngine), AMOUNT_MINTED_DSC/2);
        dscEngine.burnOurDSC(AMOUNT_MINTED_DSC/2);
        vm.stopPrank();
        (uint256 totalDSCMinted, ) = dscEngine.getUserAccountValueInfo(USER);

        assertEq(AMOUNT_MINTED_DSC/2, totalDSCMinted);
    }

    function testRevertsIfBurnAmountIsZero() public {
        vm.startPrank(USER);
        vm.expectRevert(DSCEngine.DSCEngine__MustBeGreaterThanZeroAmount.selector);
        dscEngine.burnOurDSC(0);
        vm.stopPrank();
    }

    // REDEEM COLLATERAL TESTS
    function testRedeemCollateral() public depositedCollateral {
        vm.startPrank(USER);
        dscEngine.redeemCollateral(wEth, AMOUNT_COLLATERAL);
        vm.stopPrank();

        (uint256 totalDSCMinted, uint256 totalCollateralValueInUsd) = dscEngine.getUserAccountValueInfo(USER);
        assertEq(0, totalDSCMinted);
        assertEq(0, totalCollateralValueInUsd);
    }

    function testRevertsIfRedeemAmountIsZero() public {
        vm.startPrank(USER);
        vm.expectRevert(DSCEngine.DSCEngine__MustBeGreaterThanZeroAmount.selector);
        dscEngine.redeemCollateral(wEth, 0);
        vm.stopPrank();
    }

    // DEPOSIT COLLATERAL AND MINT DSC TESTS
    function testDepositCollateralAndMintDSC() public {
        vm.startPrank(USER);
        ERC20Mock(wEth).approve(address(dscEngine), AMOUNT_COLLATERAL);
        dscEngine.depositCollateralAndMintDSC(wEth, AMOUNT_COLLATERAL, AMOUNT_MINTED_DSC);
        vm.stopPrank();

        (uint256 totalDSCMinted, uint256 totalCollateralValueInUsd) = dscEngine.getUserAccountValueInfo(USER);
        uint256 expectedCollateral = dscEngine.getTokenAmountFromUsd(wEth, totalCollateralValueInUsd);

        assertEq(AMOUNT_MINTED_DSC, totalDSCMinted);
        assertEq(AMOUNT_COLLATERAL, expectedCollateral);
    }

    // REDEEM COLLATERAL AND BURN DSC TESTS
    function testRedeemCollateralAndBurnDSC() public mintedDSC {
        vm.startPrank(USER);
        dscToken.approve(address(dscEngine), 50 ether);
        dscEngine.redeemCollateralAndBurnDSC(wEth, AMOUNT_COLLATERAL / 2, 50 ether);
        vm.stopPrank();

        (uint256 totalDSCMinted, uint256 totalCollateralValueInUsd) = dscEngine.getUserAccountValueInfo(USER);
        uint256 expectedCollateral = dscEngine.getTokenAmountFromUsd(wEth, totalCollateralValueInUsd);

        assertEq(50 ether, totalDSCMinted);
        assertEq(AMOUNT_COLLATERAL / 2, expectedCollateral);
    }

    // GET ACCOUNT COLLATERAL VALUE TEST
    function testGetAccountCollateralValue() public depositedCollateral {
        uint256 totalCollateralValue = dscEngine.getAccountCollateralValue(USER);
        uint256 expectedValue = dscEngine.getUsdValue(wEth, AMOUNT_COLLATERAL);
        assertEq(expectedValue, totalCollateralValue);
    }

    // LIQUIDATE USER TESTS
    function testLiquidateUser() public {
        vm.startPrank(USER);
        ERC20Mock(wEth).approve(address(dscEngine), AMOUNT_COLLATERAL);
        // AMOUNT_COLLATERAL = 10ETH ,  AMOUNT_MINTED_DSC = 100 USD
        dscEngine.depositCollateralAndMintDSC(wEth, AMOUNT_COLLATERAL, AMOUNT_MINTED_DSC);
        vm.stopPrank();
        int256 ethUsdUpdatedPrice = 19e8; // 1 ETH = $19 USD

        MockV3Aggregator(wethUsdPriceFeed).updateAnswer(ethUsdUpdatedPrice);
        uint256 userHealthFactor = dscEngine.getUserHealthFactor(USER);
        console.log("userHealthFactor: ",userHealthFactor);
        // liquidator will have at least 20 ETH x 19 USD = 380 USD
        uint256 collateralLiquidator = AMOUNT_COLLATERAL*2; 
        ERC20Mock(wEth).mint(LIQUIDATOR, collateralLiquidator);

        vm.startPrank(LIQUIDATOR);
        ERC20Mock(wEth).approve(address(dscEngine), collateralLiquidator);
        dscEngine.depositCollateralAndMintDSC(wEth, collateralLiquidator, AMOUNT_MINTED_DSC);
        dscToken.approve(address(dscEngine), AMOUNT_MINTED_DSC);
        dscEngine.liquidateUser(wEth, USER, AMOUNT_MINTED_DSC); // We are covering their whole debt
        vm.stopPrank();

        // Check the liquidator's balance
        uint256 expectedCollateralAmount = dscEngine.getTokenAmountFromUsd(wEth, AMOUNT_MINTED_DSC);
        uint256 bonus = (expectedCollateralAmount * 10) / 100; // 10% bonus
        uint256 expectedLiquidatorWethBalance = expectedCollateralAmount + bonus;
        uint256 actualLiquidatorWethBalance = ERC20Mock(wEth).balanceOf(LIQUIDATOR);
        assertEq(actualLiquidatorWethBalance, expectedLiquidatorWethBalance);

        // Check the user's balance
        (uint256 userDscBalance, uint256 userCollateralValue) = dscEngine.getUserAccountValueInfo(USER);
        assertEq(userDscBalance, 0); // the debt has payed
    }

    // GETTERS TESTS
    function testGetMinHealthFactor() public {
        uint256 expectedMinHealthFactor = 100;
        uint256 actualMinHealthFactor = dscEngine.getMinHealthFactor();
        assertEq(expectedMinHealthFactor, actualMinHealthFactor);
    }

    function testGetLiquidationThreshold() public {
        uint256 expectedLiquidationThreshold = 50;
        uint256 actualLiquidationThreshold = dscEngine.getLiquidationThreshold();
        assertEq(expectedLiquidationThreshold, actualLiquidationThreshold);
    }

    function testGetUserHealthFactor() public mintedDSC {
        uint256 expectedHealthFactor = 20000;
        uint256 actualHealthFactor = dscEngine.getUserHealthFactor(USER);
        assertEq(expectedHealthFactor, actualHealthFactor);
    }
}