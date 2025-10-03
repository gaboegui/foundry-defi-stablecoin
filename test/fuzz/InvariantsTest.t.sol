// SPDX-License-Identifier: MIT

/**
 * What are our invariants?  
 * 1. The total supply of DSC should be less than the total value of collateral
 * 2. Getter view functions should never revert <- evergreen invariant
 * 
 * If fail_on_reverted = true is defined in foundry.toml, we should give a set of parameters
 * provided by the Handler to have a minimun logic or order ex: 
 *  a) valid token addresses for collateral.
 *  b) dont call redeemCollateral, unless there is collateral to redeem.
 * 
 */ 
pragma solidity ^0.8.27;

import { Test } from "forge-std/Test.sol";
import { StdInvariant } from "forge-std/StdInvariant.sol";
import { DSCEngine } from "../../src/DSCEngine.sol";
import { DescentralizedStableCoin } from "../../src/DescentralizedStableCoin.sol";
import { HelperConfig } from "../../script/HelperConfig.s.sol";
import { DeployDSC } from "../../script/DeployDSC.s.sol";
import { Handler } from "./Handler.t.sol";
import { ERC20Mock } from "../mocks/ERC20Mock.sol";
import { console } from "forge-std/console.sol";

contract InvariantsTest is StdInvariant, Test {
    
    Handler handler;
    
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
        handler = new Handler(dscEngine, dsc);
        targetContract(address(handler));
    }

    //1. The total supply of DSC should be less than the total value of collateral
    function invariant_collateralValueMustHaveMoreThanTotalSupply() public view {
        uint256 totalSupplyDsc = dsc.totalSupply();
        uint256 totalWethDeposited = ERC20Mock(weth).balanceOf(address(dscEngine));
        uint256 totalWbtcDeposited = ERC20Mock(wbtc).balanceOf(address(dscEngine));

        uint256 wethValue = dscEngine.getUsdValue(weth, totalWethDeposited);
        uint256 wbtcValue = dscEngine.getUsdValue(wbtc, totalWbtcDeposited);
        uint256 totalCollateral = wethValue + wbtcValue;

        console.log("totalSupplyDsc: ", totalSupplyDsc, " totalCollateral: ", totalCollateral);
        console.log("Times mint called: ", handler.timesMintIsCalled(), " Times redeem called: ", handler.timesRedeemIsCalled());
        assert (totalCollateral >= totalSupplyDsc);
    }

}

