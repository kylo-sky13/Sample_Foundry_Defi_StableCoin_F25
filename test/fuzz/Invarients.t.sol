// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

// Invariants
// 1. Total Supply of DSC should be less than the total value of collateral.
// 2. Getter view functions should never revert <- Evergreen invariants

import {Test} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {DeployDSC} from "../../script/DeployDSC.s.sol";
import {DSCEngine} from "../../src/DSCEngine.sol";
import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
import {HelperConfig} from "../../script/HelperConfig.s.sol";
import {IERC20} from "lib/openzeppelin-contracts/contracts/token/ERC20/IERC20.sol";
import {Handler} from "test/fuzz/Handler.t.sol";
import {console} from "forge-std//console.sol";
import {ERC20Mock} from "@openzeppelin/contracts/mocks/ERC20Mock.sol";

contract OpenInvariantsTest is StdInvariant, Test {
    DeployDSC deployer;
    DSCEngine dsce;
    DecentralizedStableCoin dsc;
    HelperConfig config;
    address weth;
    address wbtc;
    Handler handler;

    function setUp() external {
        deployer = new DeployDSC();
        (dsc, dsce, config) = deployer.run();
        (, , weth, wbtc, ) = config.activeNetworkConfig();
        // targetContract(address(dsce));
        handler = new Handler(dsce, dsc);
        targetContract(address(handler));
    }

    function invariant_protocolMustHaveMoreValueThanTotalSupply() public view {
        // get value of all the collateral in the protocol
        // compare it to all debt (dsc)

        uint256 totalSupply = dsc.totalSupply();
        uint256 totalWethDeposited = IERC20(weth).balanceOf(address(dsce));
        uint256 totalWbtcDeposited = IERC20(wbtc).balanceOf(address(dsce));

        uint256 wethValue = dsce.getUSDValue(weth, totalWethDeposited);
        uint256 wbtcValue = dsce.getUSDValue(wbtc, totalWbtcDeposited);

        // Allow startup state
        if (totalSupply == 0) {
            return;
        }

        console.log("wethValue:", wethValue);
        console.log("wbtcValue:", wbtcValue);
        console.log("Times Mint Is Called:", handler.timesMintIsCalled());
        console.log("Total Supply:", totalSupply);
        uint256 totalCollateralValue;
        unchecked {
            totalCollateralValue = wethValue + wbtcValue;
        }
        if (totalCollateralValue < wethValue) {
            // overflow = unrealistic fuzz scenario
            return;
        }
        assert(totalCollateralValue >= totalSupply);
    }

    function invariant_gettersShouldNotRevert() public view {
        dsce.getAdditionalFeedPrecision();
        dsce.getCollateralTokens();
        dsce.getLiquidationBonus();
        dsce.getLiquidationThreshold();
        dsce.getMinHealthFactor();
        dsce.getPrecision();
        dsce.getDsc();
        // dsce.getTokenAmountFromUsd();
        // dsce.getCollateralTokenPriceFeed();
        // dsce.getCollateralBalanceOfUser();
        // getAccountCollateralValue();
    }
}
