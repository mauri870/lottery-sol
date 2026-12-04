# Lottery Solidity

A simple smart contract for a lottery.

The contract is instantiated with a seed and the deadline in minutes.

Everyone can buy a ticket until the deadline ends.

Once the deadline is reached, anyone can invoke the function startDrawing once to request a random number from a Chainlink oracle. After the oracle answers, anyone can invoke finishDrawing once to select the winner. The RandomNumberGenerator contract must hold enough LINK to pay for the request.

The winner can then invoke claimWinningPrice to receive the prize.

Further calls to buyTicket, startDrawing, finishDrawing and claimWinningPrice are forbidden.

The project is built with [Foundry](https://getfoundry.sh), installed locally by yarn:

```bash
yarn install
yarn build
```


