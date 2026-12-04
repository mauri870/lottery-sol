# Lottery Solidity

A simple smart contract for a lottery.

The contract is instantiated with a seed, the deadline in minutes, the random number generator and the fee percentage.

Everyone can buy a ticket until the deadline ends.

Once the deadline is reached, anyone can invoke the function startDrawing once to request a random number from a Chainlink oracle. After the oracle answers, anyone can invoke finishDrawing once to select the winner. The request is paid by a Chainlink VRF v2.5 subscription, which must hold enough LINK before startDrawing is invoked. A request that stays unfunded eventually expires, and the lottery cannot request another one.

If the drawing stalls, every player can invoke claimRefund to get the price of their tickets back, and the deployer gets back any ETH sent at deployment. Refunds open 7 days after startDrawing, or 7 days after the deadline if nobody invoked it, and only while the random number has not arrived. startDrawing is rejected once that first period has passed, and finishDrawing once any refund has been paid.

The VRF coordinator is fixed when the RandomNumberGenerator contract is deployed, and nobody can replace it. If Chainlink retires that coordinator, a new lottery has to be deployed. Before buying a ticket, check that the vrfCoordinator of the lottery's rng is the address Chainlink publishes, and that the lottery of that rng is this lottery.

The winner can then invoke claimWinningPrice to receive the prize.

The deployer takes a cut of the ticket sales, at most 10%, set at deployment and readable in feePercent. Once the winner is selected, the deployer can invoke claimFee to receive it. No fee is taken from refunds or from ETH sent at deployment.

Once the winner is selected, further calls to buyTicket, startDrawing, finishDrawing and claimRefund are forbidden, and the prize and the fee can each be claimed only once.

The project is built with [Foundry](https://getfoundry.sh), installed locally by yarn:

```bash
yarn install
yarn build
yarn test
```

## Demo

`yarn demo` simulates one round locally, with Chainlink's mock coordinator in place of the oracle:

```text
Lottery deployed (ticket 1 ETH, 5% fee, sales open 1 minute)
Each player starts with 10 ETH in their wallet
Alice buys a ticket for 1 ETH (wallet: 9 ETH)
Bob buys a ticket for 1 ETH (wallet: 9 ETH)
Carol buys a ticket for 1 ETH (wallet: 9 ETH)
Pot: 3 ETH
-- Deadline reached, ticket sales are closed
startDrawing: randomness requested
finishDrawing: winner is player #2, Carol
Carol claims the 2.85 ETH prize (wallet: 11.85 ETH)
Deployer claims the 0.15 ETH fee (pot: 0 ETH)
```

## Deploying to Sepolia

Create and fund a subscription at [vrf.chain.link](https://vrf.chain.link), then deploy with its ID, the lottery duration in minutes and the fee percentage:

```bash
VRF_SUBSCRIPTION_ID=<id> DEADLINE_MINUTES=60 FEE_PERCENT=5 yarn forge script script/Deploy.s.sol \
    --rpc-url <sepolia rpc url> --account <keystore account> --broadcast
```

Finally, add the deployed RandomNumberGenerator as a consumer of the subscription.
