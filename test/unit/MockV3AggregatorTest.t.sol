// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {MockV3Aggregator} from "../mocks/MockV3Aggregator.sol";

contract MockV3AggregatorTest is Test {
    MockV3Aggregator mock;
    uint8 constant DECIMALS = 8;
    int256 constant INITIAL_ANSWER = 2000e8;

    function setUp() public {
        mock = new MockV3Aggregator(DECIMALS, INITIAL_ANSWER);
    }

    /*//////////////////////////////////////////////////////////////
                                Constructor
    //////////////////////////////////////////////////////////////*/

    function testConstructorSetsValuesCorrectly() public view {
        // Validates initialization & auto increment
        assertEq(mock.decimals(), DECIMALS);
        assertEq(mock.latestAnswer(), INITIAL_ANSWER);
        assertEq(mock.version(), 0);
        assertEq(mock.latestRound(), 1); // increments once on deploy
        assertEq(mock.getAnswer(1), INITIAL_ANSWER);
    }

    /*//////////////////////////////////////////////////////////////
                                updateAnswer()
    //////////////////////////////////////////////////////////////*/

    function testUpdateAnswerChangesState() public {
        // Covers both normal use and repeated calls
        int256 newAnswer = 1500e8;
        uint256 oldRound = mock.latestRound();
        mock.updateAnswer(newAnswer);

        assertEq(mock.latestAnswer(), newAnswer);
        assertGt(mock.latestRound(), oldRound);
        assertEq(mock.getAnswer(mock.latestRound()), newAnswer);
        assertEq(mock.getTimestamp(mock.latestRound()), block.timestamp);
    }

    function testMultipleUpdatesIncreaseRoundCount() public {
        mock.updateAnswer(1000e8);
        mock.updateAnswer(1100e8);
        mock.updateAnswer(1200e8);

        assertEq(mock.latestRound(), 4); // constructor sets to 1 + 3 updates
    }

    /*//////////////////////////////////////////////////////////////
                            updateRoundData()
    //////////////////////////////////////////////////////////////*/

    function testUpdateRoundDataManuallySetsAllValues() public {
        // Covers full param override branch
        // move forward in time first
        vm.warp(1000);

        uint80 roundId = 77;
        int256 answer = 2500e8;
        uint256 startedAt = block.timestamp - 10;
        uint256 updatedAt = block.timestamp - 5;

        mock.updateRoundData(roundId, answer, updatedAt, startedAt);

        assertEq(mock.latestRound(), roundId);
        assertEq(mock.latestAnswer(), answer);
        assertEq(mock.latestTimestamp(), updatedAt);
        assertEq(mock.getAnswer(roundId), answer);
        assertEq(mock.getTimestamp(roundId), updatedAt);
    }

    /*//////////////////////////////////////////////////////////////
                                getRoundData()
    //////////////////////////////////////////////////////////////*/

    function testGetRoundDataReturnsCorrectValues() public {
        uint80 roundId = uint80(mock.latestRound());
        (
            uint80 id,
            int256 answer,
            uint256 startedAt,
            uint256 updatedAt,
            uint80 answeredInRound
        ) = mock.getRoundData(roundId);

        assertEq(id, roundId);
        assertEq(answer, mock.getAnswer(roundId));
        assertEq(startedAt, block.timestamp);
        assertEq(updatedAt, block.timestamp);
        assertEq(answeredInRound, roundId);
    }

    /*//////////////////////////////////////////////////////////////
                                latestRoundData()
    //////////////////////////////////////////////////////////////*/

    function testLatestRoundDataReturnsLatestValues() public {
        mock.updateAnswer(1800e8);
        (
            uint80 roundId,
            int256 answer,
            uint256 startedAt,
            uint256 updatedAt,
            uint80 answeredInRound
        ) = mock.latestRoundData();

        assertEq(roundId, uint80(mock.latestRound()));
        assertEq(answer, 1800e8);
        assertEq(answeredInRound, roundId);
        assertEq(updatedAt, block.timestamp);
    }

    /*//////////////////////////////////////////////////////////////
                                description()
    //////////////////////////////////////////////////////////////*/

    function testDescriptionIsConstant() public view {
        string memory desc = mock.description();
        assertEq(desc, "v0.6/tests/MockV3Aggregator.sol");
    }
}
