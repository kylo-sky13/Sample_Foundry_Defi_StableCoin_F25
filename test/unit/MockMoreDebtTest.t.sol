// SPDX-License-Identifier: MIT
pragma solidity 0.8.19;

import {Test} from "forge-std/Test.sol";
import {MockMoreDebtDSC} from "../mocks/MockMoreDebtDSC.sol";
import {MockV3Aggregator} from "../mocks/MockV3Aggregator.sol";

contract MockMoreDebtTest is Test {
    MockMoreDebtDSC dsc;
    MockV3Aggregator mockAggregator;
    address OWNER = makeAddr("owner");
    address USER = makeAddr("user");

    uint8 constant DECIMALS = 8;
    int256 constant INITIAL_PRICE = 2000e8;

    function setUp() public {
        vm.startPrank(OWNER);
        mockAggregator = new MockV3Aggregator(DECIMALS, INITIAL_PRICE);
        dsc = new MockMoreDebtDSC(address(mockAggregator));
        vm.stopPrank();
    }

    /*//////////////////////////////////////////////////////////////
                                mint()
    //////////////////////////////////////////////////////////////*/

    function testMintRevertsIfToIsZeroAddress() public {
        // Revert branch for invalid address
        vm.startPrank(OWNER);
        vm.expectRevert(
            MockMoreDebtDSC.DecentralizedStableCoin__NotZeroAddress.selector
        );
        dsc.mint(address(0), 100);
        vm.stopPrank();
    }

    function testMintRevertsIfAmountZero() public {
        // Revert Branch for 0 mint
        vm.startPrank(OWNER);
        vm.expectRevert(
            MockMoreDebtDSC
                .DecentralizedStableCoin__AmountMustBeMoreThanZero
                .selector
        );
        dsc.mint(USER, 0);
        vm.stopPrank();
    }

    function testOnlyOwnerCanMint() public {
        // Ownership enforcement
        vm.prank(USER);
        vm.expectRevert(); // standard Ownable revert
        dsc.mint(USER, 100);
    }

    function testMintSuccess() public {
        // Happy Path for minting
        vm.startPrank(OWNER);
        bool success = dsc.mint(USER, 100e18);
        vm.stopPrank();

        assertTrue(success);
        assertEq(dsc.balanceOf(USER), 100e18);
    }

    /*//////////////////////////////////////////////////////////////
                                burn()
    //////////////////////////////////////////////////////////////*/

    function testBurnRevertsIfAmountZero() public {
        // 0 burn revert
        vm.startPrank(OWNER);
        vm.expectRevert(
            MockMoreDebtDSC
                .DecentralizedStableCoin__AmountMustBeMoreThanZero
                .selector
        );
        dsc.burn(0);
        vm.stopPrank();
    }

    function testBurnRevertsIfAmountExceedsBalance() public {
        // Burn more than balance
        vm.startPrank(OWNER);
        vm.expectRevert(
            MockMoreDebtDSC
                .DecentralizedStableCoin__BurnAmountExceedsBalance
                .selector
        );
        dsc.burn(1e18);
        vm.stopPrank();
    }

    function testOnlyOwnerCanBurn() public {
        // Ownership check on burn
        // Owner mints some tokens to itself
        vm.startPrank(OWNER);
        dsc.mint(OWNER, 10e18);
        vm.stopPrank();

        // Non-owner tries to burn
        vm.prank(USER);
        vm.expectRevert(); // Ownable check
        dsc.burn(5e18);
    }

    function testBurnCrashesPriceAndReducesBalance() public {
        // Tests both:
        // - successful burn
        // - price crash in aggregator
        vm.startPrank(OWNER);
        dsc.mint(OWNER, 10e18);

        // Pre-burn assertions
        int256 oldPrice = mockAggregator.latestAnswer();
        assertEq(oldPrice, INITIAL_PRICE);

        // Burn
        dsc.burn(5e18);

        // Post-burn assertions
        int256 newPrice = mockAggregator.latestAnswer();
        assertEq(newPrice, 0); //
        assertEq(dsc.balanceOf(OWNER), 5e18); //
        vm.stopPrank();
    }
}
