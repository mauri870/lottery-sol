// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Script, console} from "forge-std/Script.sol";
import {VRFCoordinatorV2_5Mock} from "@chainlink/contracts/src/v0.8/vrf/mocks/VRFCoordinatorV2_5Mock.sol";
import {Lottery} from "../contracts/Lottery.sol";
import {RandomNumberGenerator} from "../contracts/RandomNumberGenerator.sol";

// One lottery round, simulated locally with a mock in place of the oracle
contract Demo is Script {
    function run() external {
        VRFCoordinatorV2_5Mock coordinator = new VRFCoordinatorV2_5Mock(0.1 ether, 1 gwei, 4e15);
        uint256 subscriptionId = coordinator.createSubscription();
        coordinator.fundSubscription(subscriptionId, 100 ether);

        RandomNumberGenerator rng = new RandomNumberGenerator(address(coordinator), bytes32(0), subscriptionId);
        Lottery lottery = new Lottery(424242, 1, address(rng));
        rng.setLottery(address(lottery));
        coordinator.addConsumer(subscriptionId, address(rng));

        console.log("Lottery deployed (ticket 1 ETH, sales open 1 minute)");

        string[3] memory names = ["Alice", "Bob", "Carol"];
        for (uint256 i = 0; i < names.length; i++) {
            address player = makeAddr(names[i]);
            vm.deal(player, 10 ether);
            vm.prank(player);
            lottery.buyTicket{value: 1 ether}();
            console.log("%s buys a ticket -> %s ETH", names[i], player.balance / 1 ether);
        }
        console.log("Pot: %s ETH", address(lottery).balance / 1 ether);

        vm.warp(block.timestamp + 61);
        console.log("-- Deadline reached, ticket sales are closed");
        lottery.startDrawing();
        console.log("startDrawing: randomness requested");

        coordinator.fulfillRandomWords(1, address(rng));
        lottery.finishDrawing();
        uint256 index = lottery.winnerPlayerIndex();
        console.log("finishDrawing: winner is player #%s, %s", index, names[index]);

        address winner = lottery.players(index);
        vm.prank(winner);
        lottery.claimWinningPrice();
        console.log(
            "%s claims -> %s ETH, pot %s ETH", names[index], winner.balance / 1 ether, address(lottery).balance / 1 ether
        );
    }
}
