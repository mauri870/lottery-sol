// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {VRFConsumerBaseV2Plus} from "@chainlink/contracts/src/v0.8/vrf/VRFConsumerBaseV2Plus.sol";
import {VRFV2PlusClient} from "@chainlink/contracts/src/v0.8/vrf/libraries/VRFV2PlusClient.sol";

contract RandomNumberGenerator is VRFConsumerBaseV2Plus {
    uint16 internal constant REQUEST_CONFIRMATIONS = 3;
    uint32 internal constant CALLBACK_GAS_LIMIT = 100_000;

    bytes32 internal keyHash;
    uint256 internal subscriptionId;

    uint256 public randomResult;
    bool public randomFulfilled;

    address public lottery;

    constructor(
        address _vrfCoordinator,
        bytes32 _keyHash,
        uint256 _subscriptionId
    ) VRFConsumerBaseV2Plus(_vrfCoordinator) {
        keyHash = _keyHash;
        subscriptionId = _subscriptionId;
    }

    /**
     * Sets the only address allowed to request randomness. Can be set once.
     */
    function setLottery(address _lottery) external onlyOwner {
        require(lottery == address(0), "The lottery is already set");
        lottery = _lottery;
    }

    /**
     * Requests randomness
     */
    function getRandomNumber() public returns (uint256 requestId) {
        require(msg.sender == lottery, "Only the lottery can request randomness");
        return
            s_vrfCoordinator.requestRandomWords(
                VRFV2PlusClient.RandomWordsRequest({
                    keyHash: keyHash,
                    subId: subscriptionId,
                    requestConfirmations: REQUEST_CONFIRMATIONS,
                    callbackGasLimit: CALLBACK_GAS_LIMIT,
                    numWords: 1,
                    extraArgs: VRFV2PlusClient._argsToBytes(
                        VRFV2PlusClient.ExtraArgsV1({nativePayment: false})
                    )
                })
            );
    }

    /**
     * Callback function used by VRF Coordinator
     */
    function fulfillRandomWords(
        uint256,
        uint256[] calldata randomWords
    ) internal override {
        randomResult = randomWords[0];
        randomFulfilled = true;
    }
}
