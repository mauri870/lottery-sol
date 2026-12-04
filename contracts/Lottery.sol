// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "./RandomNumberGenerator.sol";

contract Lottery {
    // How long a draw may stall before players can take their money back
    uint256 public constant REFUND_TIMEOUT = 7 days;

    // Largest share of the ticket sales the deployer may take
    uint256 public constant MAX_FEE_PERCENT = 10;

    // Index of the winning player
    uint256 public winnerPlayerIndex;

    // Mapping from ticket numbers to addresses
    address[] public players;

    // Mapping from addresses to the number of tickets that can be refunded
    mapping(address => uint256) public ticketCount;

    // Bool signifying that ticket sales are closed and the draw has started
    bool public drawingStarted;

    // Bool signifying that the lottery has ended
    bool lotteryEnded;

    // Bool signifying that the winner has been paid
    bool public prizeClaimed;

    // Deadline of the lottery
    uint256 public deadline;

    // Time after which a stalled lottery can be refunded
    uint256 public refundTime;

    // Bool signifying that at least one refund was paid
    bool public refunding;

    // Deployer of the contract, and the prize money added at deployment
    address public sponsor;
    uint256 public sponsoredAmount;

    // Share of the ticket sales paid to the deployer, and whether it was paid
    uint256 public feePercent;
    bool public feeClaimed;

    // Price of the lottery ticket
    uint256 public ticketPrice;

    // A seed for this contract
    uint256 seed;

    // Random Number Generator Contract
    RandomNumberGenerator public rng;

    constructor(
        uint256 _seed,
        uint256 _deadline,
        address _rng,
        uint256 _feePercent
    ) payable {
        require(_feePercent <= MAX_FEE_PERCENT, "The fee is too high");
        feePercent = _feePercent;
        deadline = block.timestamp + (_deadline * 1 minutes);
        refundTime = deadline + REFUND_TIMEOUT;
        sponsor = msg.sender;
        sponsoredAmount = msg.value;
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
            "This lottery has reached its deadline."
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
        ticketCount[msg.sender]++;
    }

    function claimWinningPrice() public lotteryHasEnded isWinner {
        require(!prizeClaimed, "The prize has already been claimed");
        prizeClaimed = true;
        uint256 amount = address(this).balance;
        if (!feeClaimed) {
            amount -= fee();
        }
        (bool success, ) = payable(msg.sender).call{value: amount}("");
        require(success, "Failed to send Ether");
    }

    // The deployer's cut. It does not apply to ETH sent at deployment
    function fee() public view returns (uint256) {
        return (players.length * ticketPrice * feePercent) / 100;
    }

    // Pays the deployer's cut, only once a winner has been selected
    function claimFee() public lotteryHasEnded {
        require(msg.sender == sponsor, "Only the deployer can claim the fee");
        require(!feeClaimed, "The fee has already been claimed");
        feeClaimed = true;
        (bool success, ) = payable(msg.sender).call{value: fee()}("");
        require(success, "Failed to send Ether");
    }

    // Requests the random number once ticket sales are over
    function startDrawing() public afterDeadline {
        require(!drawingStarted, "The drawing has already started");
        require(players.length > 0, "Not enough players participating");
        require(
            block.timestamp <= refundTime,
            "The time to start the drawing has passed"
        );

        drawingStarted = true;
        refundTime = block.timestamp + REFUND_TIMEOUT;
        rng.getRandomNumber();
    }

    // Picks the winner once the oracle has answered
    function finishDrawing() public {
        require(drawingStarted, "The drawing has not started yet");
        require(
            lotteryEnded == false,
            "The lottery has ended. Please check if you won the prize!"
        );
        require(!refunding, "The lottery is being refunded");
        require(rng.randomFulfilled(), "The random number is not available yet");

        uint256 randomNumber = rng.randomResult();
        winnerPlayerIndex = randomNumber % players.length;
        lotteryEnded = true;
    }

    // Returns the sender's money if the draw never completed
    function claimRefund() public {
        require(block.timestamp > refundTime, "Refunds are not available yet");
        require(
            lotteryEnded == false,
            "The lottery has ended. Please check if you won the prize!"
        );
        // A late answer from the oracle must not stop refunds already underway
        require(
            refunding || !drawingStarted || !rng.randomFulfilled(),
            "The random number is available, finish the drawing"
        );
        uint256 amount = ticketCount[msg.sender] * ticketPrice;
        if (msg.sender == sponsor) {
            amount += sponsoredAmount;
            sponsoredAmount = 0;
        }
        require(amount > 0, "Nothing to refund");

        refunding = true;
        ticketCount[msg.sender] = 0;
        (bool success, ) = payable(msg.sender).call{value: amount}("");
        require(success, "Failed to send Ether");
    }
}
