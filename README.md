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

## Demo

`yarn demo` runs two rounds on a local [Anvil](https://getfoundry.sh/anvil) chain, with Chainlink's mock coordinator in place of the oracle and the chain's clock moved forward to skip the waits:

```text
== Round 1: a normal draw
Lottery deployed (ticket 1 ETH, sales open 1 minute)
Alice buys a ticket -> 9999.000 ETH
Bob buys a ticket -> 9999.000 ETH
Carol buys a ticket -> 9999.000 ETH
Pot: 3.000 ETH
Drawing before the deadline:
   rejected: The lottery deadline was not reached yet.
-- 61 seconds later
Buying a late ticket:
   rejected: This lottery has reached its deadline.
startDrawing: randomness requested
Finishing before the oracle answers:
   rejected: The random number is not available yet
Mock oracle answers
finishDrawing: winner is player #2, Carol
Alice tries to claim:
   rejected: Sorry, you didn't win this time!
Carol claims -> 10002.000 ETH, pot 0.000 ETH
Claiming twice:
   rejected: The prize has already been claimed

== Round 2: the oracle never answers
Alice buys a ticket -> 9998.000 ETH
Bob buys a ticket -> 9998.000 ETH
startDrawing: randomness requested, no answer
Refund right away:
   rejected: Refunds are not available yet
-- 7 days later
Alice claims refund -> 9999.000 ETH
Bob claims refund -> 9999.000 ETH
Pot: 0.000 ETH
```

## Deploying to Sepolia

Create and fund a subscription at [vrf.chain.link](https://vrf.chain.link), then deploy with its ID and the lottery duration in minutes:

```bash
VRF_SUBSCRIPTION_ID=<id> DEADLINE_MINUTES=60 yarn forge script script/Deploy.s.sol \
    --rpc-url <sepolia rpc url> --account <keystore account> --broadcast
```

Finally, add the deployed RandomNumberGenerator as a consumer of the subscription.
