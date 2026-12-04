// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "@chainlink/contracts/src/v0.8/VRFConsumerBase.sol";

contract RandomNumberGenerator is VRFConsumerBase {
    bytes32 internal keyHash;
    uint256 internal fee;

    uint256 public randomResult;
    bool public randomFulfilled;

    address public owner;
    address public lottery;

    constructor(
        address _vrfCoordinator,
        address _link,
        bytes32 _keyhash,
        uint256 _fee
    ) VRFConsumerBase(_vrfCoordinator, _link) {
        keyHash = _keyhash;
        fee = _fee;
        owner = msg.sender;
    }

    /**
     * Sets the only address allowed to request randomness. Can be set once.
     */
    function setLottery(address _lottery) external {
        require(msg.sender == owner, "Only the owner can set the lottery");
        require(lottery == address(0), "The lottery is already set");
        lottery = _lottery;
    }

    /**
     * Requests randomness
     */
    function getRandomNumber() public returns (bytes32 requestId) {
        require(msg.sender == lottery, "Only the lottery can request randomness");
        require(
            LINK.balanceOf(address(this)) >= fee,
            "Not enough LINK - fill contract with faucet"
        );
        return requestRandomness(keyHash, fee);
    }

    /**
     * Callback function used by VRF Coordinator
     */
    function fulfillRandomness(bytes32, uint256 randomness) internal override {
        randomResult = randomness;
        randomFulfilled = true;
    }
}
