#!/usr/bin/env bash
# Runs two lottery rounds on a local Anvil chain, using the Chainlink VRF v2.5
# coordinator mock in place of the oracle. Run it with: yarn demo
set -euo pipefail
export LC_ALL=C

cd "$(dirname "$0")/.."
FOUNDRY=script/foundry.sh
PORT=8599
RPC=http://127.0.0.1:$PORT
MOCK=node_modules/@chainlink/contracts/src/v0.8/vrf/mocks/VRFCoordinatorV2_5Mock.sol:VRFCoordinatorV2_5Mock
KEY_HASH=0x0000000000000000000000000000000000000000000000000000000000000000

cast() { "$FOUNDRY" cast "$@"; }
forge() { "$FOUNDRY" forge "$@"; }

"$FOUNDRY" anvil --port $PORT --silent &
ANVIL=$!
trap 'kill $ANVIL 2>/dev/null' EXIT
for _ in $(seq 50); do
    cast block-number --rpc-url $RPC >/dev/null 2>&1 && break
    sleep 0.2
done
kill -0 $ANVIL 2>/dev/null || { echo "anvil did not start, is port $PORT in use?" >&2; exit 1; }

read -r DEPLOYER ALICE BOB CAROL _ <<<"$(cast rpc eth_accounts --rpc-url $RPC | tr -d '[]"' | tr ',' ' ')"

# create <contract> [forge create arguments], prints the deployed address
create() {
    local target=$1
    shift
    forge create "$target" --rpc-url $RPC --unlocked --from "$DEPLOYER" --broadcast "$@" |
        awk '/Deployed to:/{print $3}'
}

send() {
    local from=$1
    shift
    cast send --rpc-url $RPC --unlocked --from "$from" "$@" >/dev/null
}

call() { cast call --rpc-url $RPC "$@" | awk '{print $1}'; }

balance() { printf '%.3f ETH' "$(cast from-wei "$(cast balance --rpc-url $RPC "$1")")"; }

warp() {
    cast rpc evm_increaseTime "$1" --rpc-url $RPC >/dev/null
    cast rpc evm_mine --rpc-url $RPC >/dev/null
}

rejects() {
    local from=$1 output
    shift
    if output=$(cast send --rpc-url $RPC --unlocked --from "$from" "$@" 2>&1); then
        echo "   unexpected success" >&2
        exit 1
    fi
    echo "   rejected: $(grep -o 'execution reverted: [^"]*' <<<"$output" | head -1 |
        sed 's/execution reverted: //; s/, data:.*//')"
}

name() {
    case $1 in
    "$ALICE") echo Alice ;;
    "$BOB") echo Bob ;;
    "$CAROL") echo Carol ;;
    esac
}

COORDINATOR=$(create $MOCK --constructor-args 100000000000000000 1000000000 4000000000000000)
send "$DEPLOYER" "$COORDINATOR" "createSubscription()"
SUBSCRIPTION=$(cast call --rpc-url $RPC "$COORDINATOR" "getActiveSubscriptionIds(uint256,uint256)(uint256[])" 0 1 |
    tr -d '[]' | awk '{print $1}')
send "$DEPLOYER" "$COORDINATOR" "fundSubscription(uint256,uint256)" "$SUBSCRIPTION" 100000000000000000000

new_lottery() {
    RNG=$(create contracts/RandomNumberGenerator.sol:RandomNumberGenerator \
        --constructor-args "$COORDINATOR" $KEY_HASH "$SUBSCRIPTION")
    LOTTERY=$(create contracts/Lottery.sol:Lottery --constructor-args 424242 1 "$RNG")
    send "$DEPLOYER" "$RNG" "setLottery(address)" "$LOTTERY"
    send "$DEPLOYER" "$COORDINATOR" "addConsumer(uint256,address)" "$SUBSCRIPTION" "$RNG"
}

buy() {
    send "$1" "$LOTTERY" "buyTicket()" --value 1ether
    echo "$(name "$1") buys a ticket -> $(balance "$1")"
}

echo "== Round 1: a normal draw"
new_lottery
echo "Lottery deployed (ticket 1 ETH, sales open 1 minute)"
buy "$ALICE"
buy "$BOB"
buy "$CAROL"
echo "Pot: $(balance "$LOTTERY")"
echo "Drawing before the deadline:"
rejects "$DEPLOYER" "$LOTTERY" "startDrawing()"
warp 61
echo "-- 61 seconds later"
echo "Buying a late ticket:"
rejects "$ALICE" "$LOTTERY" "buyTicket()" --value 1ether
send "$DEPLOYER" "$LOTTERY" "startDrawing()"
echo "startDrawing: randomness requested"
echo "Finishing before the oracle answers:"
rejects "$DEPLOYER" "$LOTTERY" "finishDrawing()"
send "$DEPLOYER" "$COORDINATOR" "fulfillRandomWords(uint256,address)" 1 "$RNG"
echo "Mock oracle answers"
send "$DEPLOYER" "$LOTTERY" "finishDrawing()"
INDEX=$(call "$LOTTERY" "winnerPlayerIndex()(uint256)")
# eth_accounts is lower case, while cast checksums decoded addresses
WINNER=$(call "$LOTTERY" "players(uint256)(address)" "$INDEX" | tr '[:upper:]' '[:lower:]')
echo "finishDrawing: winner is player #$INDEX, $(name "$WINNER")"
if [ "$WINNER" = "$ALICE" ]; then LOSER=$BOB; else LOSER=$ALICE; fi
echo "$(name "$LOSER") tries to claim:"
rejects "$LOSER" "$LOTTERY" "claimWinningPrice()"
send "$WINNER" "$LOTTERY" "claimWinningPrice()"
echo "$(name "$WINNER") claims -> $(balance "$WINNER"), pot $(balance "$LOTTERY")"
echo "Claiming twice:"
rejects "$WINNER" "$LOTTERY" "claimWinningPrice()"

echo
echo "== Round 2: the oracle never answers"
new_lottery
buy "$ALICE"
buy "$BOB"
warp 61
send "$DEPLOYER" "$LOTTERY" "startDrawing()"
echo "startDrawing: randomness requested, no answer"
echo "Refund right away:"
rejects "$ALICE" "$LOTTERY" "claimRefund()"
warp 604801
echo "-- 7 days later"
for player in "$ALICE" "$BOB"; do
    send "$player" "$LOTTERY" "claimRefund()"
    echo "$(name "$player") claims refund -> $(balance "$player")"
done
echo "Pot: $(balance "$LOTTERY")"
