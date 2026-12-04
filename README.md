# Lottery Solidity

A simple smart contract for a lottery.

The contract is instantiated with a seed and the deadline in minutes.

Everyone can buy a ticket until the deadline ends.

Once the deadline is reached, anyone can invoke the function startDrawing once to request a random number from a Chainlink oracle. After the oracle answers, anyone can invoke finishDrawing once to select the winner. The request is paid by a Chainlink VRF v2.5 subscription, which must hold enough LINK before startDrawing is invoked. A request that stays unfunded eventually expires, and the lottery cannot request another one.

If the drawing stalls, every player can invoke claimRefund to get the price of their tickets back, and the deployer gets back any ETH sent at deployment. Refunds open 7 days after startDrawing, or 7 days after the deadline if nobody invoked it, and only while the random number has not arrived. startDrawing is rejected once that first period has passed, and finishDrawing once any refund has been paid.

The owner of the RandomNumberGenerator contract can replace the VRF coordinator, so players have to trust the deployer.

The winner can then invoke claimWinningPrice to receive the prize.

Once the winner is selected, further calls to buyTicket, startDrawing, finishDrawing and claimRefund are forbidden, and the prize can be claimed only once.

The project is built with [Foundry](https://getfoundry.sh), installed locally by yarn:

```bash
yarn install
yarn build
yarn test
```

## Deploying to Sepolia

Create and fund a subscription at [vrf.chain.link](https://vrf.chain.link), then deploy with its ID and the lottery duration in minutes:

```bash
VRF_SUBSCRIPTION_ID=<id> DEADLINE_MINUTES=60 yarn forge script script/Deploy.s.sol \
    --rpc-url <sepolia rpc url> --account <keystore account> --broadcast
```

Finally, add the deployed RandomNumberGenerator as a consumer of the subscription.


