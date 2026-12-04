// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {VRFCoordinatorV2_5Mock} from "@chainlink/contracts/src/v0.8/vrf/mocks/VRFCoordinatorV2_5Mock.sol";
import {Lottery} from "../contracts/Lottery.sol";
import {RandomNumberGenerator} from "../contracts/RandomNumberGenerator.sol";

contract LotteryTest is Test {
    uint256 constant TICKET = 1 ether;
    uint256 constant REQUEST_ID = 1;
    uint256 constant FEE_PERCENT = 5;

    VRFCoordinatorV2_5Mock coordinator;
    RandomNumberGenerator rng;
    Lottery lottery;
    uint256 subscriptionId;

    address alice = makeAddr("alice");
    address bob = makeAddr("bob");
    address carol = makeAddr("carol");

    // The test contract deploys the lottery, so it receives the fee
    receive() external payable {}

    function setUp() public {
        coordinator = new VRFCoordinatorV2_5Mock(0.1 ether, 1 gwei, 4e15);
        subscriptionId = coordinator.createSubscription();
        coordinator.fundSubscription(subscriptionId, 100 ether);

        rng = new RandomNumberGenerator(address(coordinator), bytes32(0), subscriptionId);
        lottery = new Lottery(424242, 1, address(rng), FEE_PERCENT);
        rng.setLottery(address(lottery));
        coordinator.addConsumer(subscriptionId, address(rng));
    }

    function buy(address player) internal {
        hoax(player, TICKET);
        lottery.buyTicket{value: TICKET}();
    }

    function closeSales() internal {
        vm.warp(lottery.deadline() + 1);
    }

    function fulfill(uint256 word) internal {
        uint256[] memory words = new uint256[](1);
        words[0] = word;
        coordinator.fulfillRandomWordsWithOverride(REQUEST_ID, address(rng), words);
    }

    function draw(uint256 word) internal {
        closeSales();
        lottery.startDrawing();
        fulfill(word);
        lottery.finishDrawing();
    }

    function test_BuyTicket() public {
        buy(alice);

        assertEq(lottery.players(0), alice);
        assertEq(address(lottery).balance, TICKET);
    }

    function test_BuyTicketRejectsWrongPrice() public {
        vm.expectRevert("The transaction value did not match the predefined ticket price");
        lottery.buyTicket{value: TICKET - 1}();
    }

    function test_BuyTicketRejectsAfterDeadline() public {
        closeSales();

        vm.expectRevert("This lottery has reached its deadline.");
        lottery.buyTicket{value: TICKET}();
    }

    function test_StartDrawingRejectsBeforeDeadline() public {
        buy(alice);

        vm.expectRevert("The lottery deadline was not reached yet.");
        lottery.startDrawing();
    }

    function test_StartDrawingRejectsWithoutPlayers() public {
        closeSales();

        vm.expectRevert("Not enough players participating");
        lottery.startDrawing();
    }

    function test_StartDrawingOnlyOnce() public {
        buy(alice);
        closeSales();
        lottery.startDrawing();

        vm.expectRevert("The drawing has already started");
        lottery.startDrawing();
    }

    function test_FinishDrawingRejectsBeforeStart() public {
        vm.expectRevert("The drawing has not started yet");
        lottery.finishDrawing();
    }

    function test_FinishDrawingWaitsForRandomness() public {
        buy(alice);
        closeSales();
        lottery.startDrawing();

        vm.expectRevert("The random number is not available yet");
        lottery.finishDrawing();
    }

    function test_FinishDrawingOnlyOnce() public {
        buy(alice);
        draw(0);

        vm.expectRevert("The lottery has ended. Please check if you won the prize!");
        lottery.finishDrawing();
    }

    function test_FirstPlayerCanWin() public {
        buy(alice);
        buy(bob);
        draw(2);

        assertEq(lottery.winnerPlayerIndex(), 0);
    }

    function testFuzz_WinnerIsAPlayer(uint256 word, uint8 count) public {
        uint256 players = bound(count, 1, 20);
        for (uint256 i = 0; i < players; i++) {
            buy(alice);
        }
        draw(word);

        assertEq(lottery.winnerPlayerIndex(), word % players);
    }

    function test_WinnerClaimsPrize() public {
        buy(alice);
        buy(bob);
        buy(carol);
        draw(1);

        vm.prank(bob);
        lottery.claimWinningPrice();

        assertEq(bob.balance, 2.85 ether);
        assertEq(address(lottery).balance, 0.15 ether);
    }

    function test_DeployerClaimsFee() public {
        buy(alice);
        buy(bob);
        draw(0);
        uint256 before = address(this).balance;

        lottery.claimFee();
        vm.prank(alice);
        lottery.claimWinningPrice();

        assertEq(address(this).balance - before, 0.1 ether);
        assertEq(alice.balance, 1.9 ether);
        assertEq(address(lottery).balance, 0);
    }

    function test_DeployerClaimsFeeAfterWinner() public {
        buy(alice);
        draw(0);
        vm.prank(alice);
        lottery.claimWinningPrice();
        uint256 before = address(this).balance;

        lottery.claimFee();

        assertEq(address(this).balance - before, 0.05 ether);
        assertEq(address(lottery).balance, 0);
    }

    function test_FeeSkipsDeploymentFunds() public {
        rng = new RandomNumberGenerator(address(coordinator), bytes32(0), subscriptionId);
        lottery = new Lottery{value: 5 ether}(424242, 1, address(rng), FEE_PERCENT);
        rng.setLottery(address(lottery));
        coordinator.addConsumer(subscriptionId, address(rng));
        buy(alice);

        assertEq(lottery.fee(), 0.05 ether);
    }

    function test_ClaimFeeRejectsBeforeDrawingFinishes() public {
        buy(alice);
        closeSales();

        vm.expectRevert("Lottery is still ongoing");
        lottery.claimFee();
    }

    function test_ClaimFeeOnlyDeployer() public {
        buy(alice);
        draw(0);

        vm.prank(alice);
        vm.expectRevert("Only the deployer can claim the fee");
        lottery.claimFee();
    }

    function test_ClaimFeeOnlyOnce() public {
        buy(alice);
        draw(0);
        lottery.claimFee();

        vm.expectRevert("The fee has already been claimed");
        lottery.claimFee();
    }

    function test_ConstructorRejectsHighFee() public {
        uint256 tooHigh = lottery.MAX_FEE_PERCENT() + 1;

        vm.expectRevert("The fee is too high");
        new Lottery(424242, 1, address(rng), tooHigh);
    }

    function test_ClaimRejectsLoser() public {
        buy(alice);
        buy(bob);
        draw(1);

        vm.prank(alice);
        vm.expectRevert("Sorry, you didn't win this time!");
        lottery.claimWinningPrice();
    }

    function test_ClaimRejectsBeforeDrawingFinishes() public {
        buy(alice);
        closeSales();
        lottery.startDrawing();
        fulfill(0);

        vm.prank(alice);
        vm.expectRevert("Lottery is still ongoing");
        lottery.claimWinningPrice();
    }

    function test_ClaimOnlyOnce() public {
        buy(alice);
        draw(0);
        vm.startPrank(alice);
        lottery.claimWinningPrice();

        vm.expectRevert("The prize has already been claimed");
        lottery.claimWinningPrice();
    }

    function stall() internal {
        vm.warp(lottery.refundTime() + 1);
    }

    function refund(address player) internal {
        vm.prank(player);
        lottery.claimRefund();
    }

    function test_RefundWhenOracleNeverAnswers() public {
        buy(alice);
        buy(bob);
        buy(alice);
        closeSales();
        lottery.startDrawing();
        stall();

        refund(alice);
        refund(bob);

        assertEq(alice.balance, 2 * TICKET);
        assertEq(bob.balance, TICKET);
        assertEq(address(lottery).balance, 0);
    }

    function test_RefundWhenDrawingNeverStarts() public {
        buy(alice);
        stall();

        refund(alice);

        assertEq(alice.balance, TICKET);
    }

    function test_RefundWhenRequestKeepsReverting() public {
        coordinator.removeConsumer(subscriptionId, address(rng));
        buy(alice);
        closeSales();
        vm.expectRevert();
        lottery.startDrawing();
        stall();

        refund(alice);

        assertEq(alice.balance, TICKET);
    }

    function test_RefundRejectsBeforeTimeout() public {
        buy(alice);
        vm.warp(lottery.refundTime());

        vm.expectRevert("Refunds are not available yet");
        refund(alice);
    }

    function test_StartDrawingRestartsRefundTimer() public {
        buy(alice);
        vm.warp(lottery.refundTime());
        lottery.startDrawing();

        assertEq(lottery.refundTime(), block.timestamp + lottery.REFUND_TIMEOUT());
        vm.warp(block.timestamp + 1);
        vm.expectRevert("Refunds are not available yet");
        refund(alice);
    }

    function test_StartDrawingRejectsAfterRefundTime() public {
        buy(alice);
        stall();

        vm.expectRevert("The time to start the drawing has passed");
        lottery.startDrawing();
    }

    function test_RefundOnlyOnce() public {
        buy(alice);
        buy(bob);
        stall();
        refund(alice);

        vm.expectRevert("Nothing to refund");
        refund(alice);
    }

    function test_RefundRejectsNonPlayer() public {
        buy(alice);
        stall();

        vm.expectRevert("Nothing to refund");
        refund(carol);
        assertFalse(lottery.refunding());
    }

    function test_RefundRejectsOnceRandomnessArrived() public {
        buy(alice);
        buy(bob);
        closeSales();
        lottery.startDrawing();
        fulfill(0);
        stall();

        vm.expectRevert("The random number is available, finish the drawing");
        refund(bob);
        lottery.finishDrawing();
    }

    function test_RefundRejectsAfterDrawingFinishes() public {
        buy(alice);
        buy(bob);
        draw(0);
        stall();

        vm.expectRevert("The lottery has ended. Please check if you won the prize!");
        refund(bob);
    }

    function test_LateRandomnessDoesNotInterruptRefunds() public {
        buy(alice);
        buy(bob);
        closeSales();
        lottery.startDrawing();
        stall();
        refund(alice);
        fulfill(1);

        vm.expectRevert("The lottery is being refunded");
        lottery.finishDrawing();
        refund(bob);
        assertEq(bob.balance, TICKET);
    }

    function test_SponsorGetsDeploymentFundsBack() public {
        hoax(carol, 5 ether);
        lottery = new Lottery{value: 5 ether}(424242, 1, address(rng), FEE_PERCENT);
        buy(alice);
        stall();

        refund(carol);
        refund(alice);

        assertEq(carol.balance, 5 ether);
        assertEq(alice.balance, TICKET);
        assertEq(address(lottery).balance, 0);
        vm.expectRevert("Nothing to refund");
        refund(carol);
    }

    function test_RefundWhenOwnerRegistersAnotherRequester() public {
        rng = new RandomNumberGenerator(address(coordinator), bytes32(0), subscriptionId);
        lottery = new Lottery(424242, 1, address(rng), FEE_PERCENT);
        rng.setLottery(address(this));
        coordinator.addConsumer(subscriptionId, address(rng));
        buy(alice);
        rng.getRandomNumber();
        fulfill(0);
        stall();

        refund(alice);

        assertEq(alice.balance, TICKET);
    }

    function test_NoRandomnessWhileSalesAreOpen() public {
        buy(alice);

        vm.expectRevert(VRFCoordinatorV2_5Mock.InvalidRequest.selector);
        fulfill(0);
        assertFalse(rng.randomFulfilled());
    }

    function test_OnlyLotteryRequestsRandomness() public {
        vm.expectRevert("Only the lottery can request randomness");
        rng.getRandomNumber();
    }

    function test_SetLotteryOnlyOnce() public {
        vm.expectRevert("The lottery is already set");
        rng.setLottery(alice);
    }

    function test_SetLotteryOnlyOwner() public {
        vm.prank(alice);
        vm.expectRevert("Only the owner can set the lottery");
        rng.setLottery(alice);
    }

    function test_OnlyCoordinatorFulfills() public {
        uint256[] memory words = new uint256[](1);

        vm.expectRevert("Only the VRF coordinator can fulfill");
        rng.rawFulfillRandomWords(REQUEST_ID, words);
    }

    function test_OwnerCannotReplaceCoordinator() public {
        (bool success, ) = address(rng).call(abi.encodeWithSignature("setCoordinator(address)", address(this)));

        assertFalse(success);
        assertEq(address(rng.vrfCoordinator()), address(coordinator));
    }
}
