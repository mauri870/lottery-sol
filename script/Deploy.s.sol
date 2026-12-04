// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Script} from "forge-std/Script.sol";
import {Lottery} from "../contracts/Lottery.sol";
import {RandomNumberGenerator} from "../contracts/RandomNumberGenerator.sol";

contract Deploy is Script {
    // Chainlink VRF v2.5 on Sepolia
    // https://docs.chain.link/vrf/v2-5/supported-networks
    address constant VRF_COORDINATOR = 0x9DdfaCa8183c41ad55329BdeeD9F6A8d53168B1B;
    bytes32 constant KEY_HASH = 0x787d74caea10b2b357790d5b5247c2f63d1d91572a9846f780606e4d953677ae;

    function run() external returns (Lottery lottery, RandomNumberGenerator rng) {
        uint256 subscriptionId = vm.envUint("VRF_SUBSCRIPTION_ID");
        uint256 deadlineMinutes = vm.envUint("DEADLINE_MINUTES");
        uint256 feePercent = vm.envUint("FEE_PERCENT");

        vm.startBroadcast();
        rng = new RandomNumberGenerator(VRF_COORDINATOR, KEY_HASH, subscriptionId);
        lottery = new Lottery(424242, deadlineMinutes, address(rng), feePercent);
        rng.setLottery(address(lottery));
        vm.stopBroadcast();
    }
}
