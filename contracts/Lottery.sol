// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "./RandomNumberGenerator.sol";

contract Lottery {
    // Index of the winning player
    uint256 public winnerPlayerIndex;

    // Mapping from ticket numbers to addresses
    address[] public players;

    // Bool signifying that ticket sales are closed and the draw has started
    bool public drawingStarted;

    // Bool signifying that the lottery has ended
    bool lotteryEnded;

    // Bool signifying that the winner has been paid
    bool public prizeClaimed;

    // Deadline of the lottery
    uint256 public deadline;

    // Price of the lottery ticket
    uint256 public ticketPrice;

    // A seed for this contract
    uint256 seed;

    // Random Number Generator Contract
    RandomNumberGenerator rng;

    constructor(
        uint256 _seed,
        uint256 _deadline,
        address _rng
    ) payable {
        deadline = block.timestamp + (_deadline * 1 minutes);
        ticketPrice = 1 ether;
        seed = _seed;
        rng = RandomNumberGenerator(_rng);
    }

    modifier afterDeadline() {
        require(
            block.timestamp > deadline,
            "The lottery deadline was not reached yet."
        );
        _;
    }

    modifier withinDeadline() {
        require(
            block.timestamp <= deadline,
            "This lottery has has reached it's deadline."
        );
        _;
    }

    modifier lotteryHasEnded() {
        require(block.timestamp > deadline, "This lottery is still open.");
        require(lotteryEnded, "Lottery is still ongoing");
        _;
    }

    modifier isWinner() {
        require(
            msg.sender == players[winnerPlayerIndex],
            "Sorry, you didn't win this time!"
        );
        _;
    }

    // Buys a new ticket
    function buyTicket() public payable withinDeadline {
        require(
            msg.value == ticketPrice,
            "The transaction value did not match the predefined ticket price"
        );
        players.push(msg.sender);
    }

    function claimWinningPrice() public lotteryHasEnded isWinner {
        require(!prizeClaimed, "The prize has already been claimed");
        prizeClaimed = true;
        uint256 amount = address(this).balance;
        (bool success, ) = payable(msg.sender).call{value: amount}("");
        require(success, "Failed to send Ether");
    }

    // Requests the random number once ticket sales are over
    function startDrawing() public afterDeadline {
        require(!drawingStarted, "The drawing has already started");
        require(players.length > 0, "Not enough players participating");

        drawingStarted = true;
        rng.getRandomNumber();
    }

    // Picks the winner once the oracle has answered
    function finishDrawing() public {
        require(drawingStarted, "The drawing has not started yet");
        require(
            lotteryEnded == false,
            "The lottery has ended. Please check if you won the price!"
        );
        require(rng.randomFulfilled(), "The random number is not available yet");

        uint256 randomNumber = rng.randomResult();
        winnerPlayerIndex = randomNumber % players.length;
        lotteryEnded = true;
    }
}
