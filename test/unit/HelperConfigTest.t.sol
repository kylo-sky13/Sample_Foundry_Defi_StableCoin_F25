// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;
import {Test} from "forge-std/Test.sol";
import {HelperConfig} from "../../script/HelperConfig.s.sol";

contract HelperConfigTest is Test {
    HelperConfig helper;

    function setUp() public {
        helper = new HelperConfig();
    }

    /**
     * @notice Covers the sepolia branch in the constructor
     */

    function testConstructorSetsSepoliaConfigWhenChainIsSepolia() public {
        vm.chainId(11155111);
        HelperConfig config = new HelperConfig();

        (
            address wethUSDPriceFeed,
            address wbtcUSDPriceFeed,
            address weth,
            address wbtc,
            uint256 deployerKey
        ) = config.activeNetworkConfig();

        assertEq(wethUSDPriceFeed, 0x694AA1769357215DE4FAC081bf1f309aDC325306);
        assertEq(wbtcUSDPriceFeed, 0x1b44F3514812d835EB1BDB0acB33d3fA3351Ee43);
        assertTrue(deployerKey != 0);
        assertTrue(weth != address(0));
        assertTrue(wbtc != address(0));
    }

    /**
     * @notice Covers "already has config" branch in getOrCreateAnvilETHConfig()
     */

    function testGetOrCreateAnvilETHConfigReturnsExistingConfig() public {
        vm.chainId(31337);
        HelperConfig helper = new HelperConfig();

        (
            address wethUSDPriceFeed1,
            address wbtcUSDPriceFeed1,
            address weth1,
            address wbtc1,
            uint256 deployerKey1
        ) = helper.activeNetworkConfig();

        (
            address wethUSDPriceFeed2,
            address wbtcUSDPriceFeed2,
            address weth2,
            address wbtc2,
            uint256 deployerKey2
        ) = helper.activeNetworkConfig();

        // Ensure the same config is returned (since it's already created)
        assertEq(wethUSDPriceFeed1, wethUSDPriceFeed2);
        assertEq(wbtcUSDPriceFeed1, wbtcUSDPriceFeed2);
        assertEq(weth1, weth2);
        assertEq(wbtc1, wbtc2);
        assertEq(deployerKey1, deployerKey2);
    }

    function testConstructorSetsAnvilConfigWhenChainIsLocal() public {
        vm.chainId(31337);
        HelperConfig helper = new HelperConfig();

        (
            address wethUSDPriceFeed,
            address wbtcUSDPriceFeed,
            address weth,
            address wbtc,
            uint256 deployerKey
        ) = helper.activeNetworkConfig();

        // Check that the mock price feeds and tokens were deployed
        assertTrue(wethUSDPriceFeed != address(0), "WETH price feed not set");
        assertTrue(wbtcUSDPriceFeed != address(0), "WBTC price feed not set");
        assertTrue(weth != address(0), "WETH token not set");
        assertTrue(wbtc != address(0), "WBTC token not set");
        assertEq(deployerKey, helper.DEFAULT_ANVIL_KEY());
    }

    function testGetSepoliaETHConfigReturnsExpectedValues() public {
        HelperConfig helper = new HelperConfig();
        HelperConfig.NetworkConfig memory config = helper.getSepoliaETHConfig();

        assertEq(
            config.wethUSDPriceFeed,
            0x694AA1769357215DE4FAC081bf1f309aDC325306,
            "Wrong WETH/USD feed"
        );
        assertEq(
            config.wbtcUSDPriceFeed,
            0x1b44F3514812d835EB1BDB0acB33d3fA3351Ee43,
            "Wrong WBTC/USD feed"
        );
        assertEq(
            config.weth,
            0xdd13E55209Fd76AfE204dBda4007C227904f0a81,
            "Wrong WETH address"
        );
        assertEq(
            config.wbtc,
            0x8f3Cf7ad23Cd3CaDbD9735AFf958023239c6A063,
            "Wrong WBTC address"
        );
    }
}
