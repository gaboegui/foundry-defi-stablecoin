// SPDX-License-Identifier: MIT

/**
 * What are our invariants?  
 * 1. The total supply of DSC should be less than the total value of collateral
 * 2. Getter view functions should never revert <- evergreen invariant
 * 
 * If fail_on_reverted = false is defined in foundry.toml, will pass a superficial test of overall contract functionality.
 * 
 */ 
pragma solidity ^0.8.27;

import { Test, console } from "forge-std/Test.sol";
import { StdInvariant } from "forge-std/StdInvariant.sol";
import { DSCEngine } from "../../src/DSCEngine.sol";
import { DescentralizedStableCoin } from "../../src/DescentralizedStableCoin.sol";
import { HelperConfig } from "../../script/HelperConfig.s.sol";
import { DeployDSC } from "../../script/DeployDSC.s.sol";
import { ERC20Mock } from "../mocks/ERC20Mock.sol";

contract OpenInvariantsTest is StdInvariant, Test {
    DeployDSC deployer;
    DSCEngine dscEngine;
    DescentralizedStableCoin dsc;
    HelperConfig helperConfig;
    address weth;
    address wbtc;
    
    function setUp() external {
        deployer = new DeployDSC();
        (dsc, dscEngine, helperConfig ) = deployer.run();
        (,, weth, wbtc, ) = helperConfig.activeNetworkConfig();

        // all Invariants will be Open over this
        targetContract(address(dscEngine));
    }

    //1. The total supply of DSC should be less than the total value of collateral
    function invariant_protocolCollateralValueMustHaveMoreThanTotalSupply() public {
        uint256 totalSupplyDsc = dsc.totalSupply();
        uint256 totalWethDeposited = ERC20Mock(weth).balanceOf(address(dscEngine));
        uint256 totalWbtcDeposited = ERC20Mock(wbtc).balanceOf(address(dscEngine));

        uint256 wethValue = dscEngine.getUsdValue(weth, totalWethDeposited);
        uint256 wbtcValue = dscEngine.getUsdValue(wbtc, totalWbtcDeposited);
        uint256 totalCollateral = wethValue + wbtcValue;

        console.log("totalSupplyDsc: ", totalSupplyDsc, " totalCollateral: ", totalCollateral);
        assert (totalCollateral >= totalSupplyDsc);
    }

    //2. Getter view functions should never revert <- evergreen invariant
    function invariant_gettersCantRevert() public view {
        dscEngine.getAdditionalFeedPrecision();
        dscEngine.getMinHealthFactor();
        dscEngine.getPrecision();
        dscEngine.getLiquidationThreshold();
        // dscEngine.getCollateralTokenPriceFeed();
        // dscEngine.getCollateralBalanceOfUser();
        // getAccountCollateralValue();
    }
}

