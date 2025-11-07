// SPDX-License-Identifier: MIT
pragma solidity 0.8.19;

import {Test} from "forge-std/Test.sol";
import {MockFailedMintDSC} from "../mocks/MocksFailMintDSC.sol";

contract MockFailedMintDSCTest is Test {
    MockFailedMintDSC public mockDSC;
    address public owner = address(this);
    address public user = makeAddr("user");

    function setUp() public {
        mockDSC = new MockFailedMintDSC();
    }

    /*//////////////////////////////////////////////////////////////
                                MINT TESTS
    //////////////////////////////////////////////////////////////*/

    function testMintFailsAlways() public {
        // Verifies that mint() always returns false, but still mints tokens.
        bool success = mockDSC.mint(user, 100 ether);
        assertFalse(success, "Mint should always return false");
        assertEq(
            mockDSC.balanceOf(user),
            100 ether,
            "Mint still mints tokens despite returning false"
        );
    }

    function testMintRevertsOnZeroAddress() public {
        // _to == address(0)
        vm.expectRevert(
            MockFailedMintDSC.DecentralizedStableCoin__NotZeroAddress.selector
        );
        mockDSC.mint(address(0), 100 ether);
    }

    function testMintRevertsOnZeroAmount() public {
        vm.expectRevert(
            MockFailedMintDSC
                .DecentralizedStableCoin__AmountMustBeMoreThanZero
                .selector
        );
        mockDSC.mint(user, 0);
    }

    function testOnlyOwnerCanMint() public {
        vm.prank(user);
        vm.expectRevert("Ownable: caller is not the owner");
        mockDSC.mint(user, 100 ether);
    }

    /*//////////////////////////////////////////////////////////////
                                BURN TESTS
    //////////////////////////////////////////////////////////////*/

    function testBurnRevertsOnZeroAmount() public {
        vm.expectRevert(
            MockFailedMintDSC
                .DecentralizedStableCoin__AmountMustBeMoreThanZero
                .selector
        );
        mockDSC.burn(0);
    }

    function testBurnRevertsIfExceedsBalance() public {
        vm.expectRevert(
            MockFailedMintDSC
                .DecentralizedStableCoin__BurnAmountExceedsBalance
                .selector
        );
        mockDSC.burn(1 ether);
    }

    function testBurnReducesBalance() public {
        mockDSC.mint(owner, 10 ether);
        uint256 prevBalance = mockDSC.balanceOf(owner);
        mockDSC.burn(4 ether);
        assertEq(mockDSC.balanceOf(owner), prevBalance - 4 ether);
    }

    function testOnlyOwnerCanBurn() public {
        mockDSC.mint(owner, 10 ether);
        vm.prank(user);
        vm.expectRevert("Ownable: caller is not the owner");
        mockDSC.burn(1 ether);
    }
}
