# DripScheduler — Set It and Forget It

Recurring drip payments that run themselves. A user creates a schedule once;
after that, no keeper bot, no cron job, and no manual transaction is needed.
Reactive Network's Cron ticks drive a reactive contract on Lasna testnet,
which requests a callback to a vault on Ethereum Sepolia that releases each
drip on time.

Built for the Reactive Omni Buildathon, track **Set It and Forget It**.

## How it works

1. `DripScheduler` (Reactive Lasna) subscribes to the network's `Cron10`
   events (one tick roughly every 10 seconds).
2. On every tick, `react()` walks the active schedules. When a schedule is
   due, it requests a callback through the system contract
   (`requestCallbackV_1_0`) to Ethereum Sepolia.
3. `DripVault` (Ethereum Sepolia) authenticates the callback twice — caller
   must be the Sepolia callback proxy, and the injected sender must be the
   DripScheduler — then releases the drip to the beneficiary and emits
   `Released`.
4. The schedule repeats on its interval until its payments run out, then
   deactivates itself.

Use cases: allowances, subscription payouts, vesting drips, grant tranches —
any recurring payment that today needs a keeper or a human remembering.

## Live deployment (testnet)

- DripScheduler (Reactive Lasna, chain 5318007):
  `0x1fd8D7dDdDB402AAd2Adff253705C80941015808`
- DripVault (Ethereum Sepolia, chain 11155111):
  `0xb44089f8A67a5D42078a3AbaA1c888496Bc5a023`

## Verified loop (schedule #0: 0.001 ETH × 3, every 3 ticks)

Reactive transactions on Lasna (`DripTriggered`):

- `0x2b829d7490c6fb064578690da95bd0e3b147cbab2fbff2bd2d2e201a97002b5f`
- `0x41c9902301b7d96b2ed40af3485f626a7c2cfc6e0af93bd47761a4a6ef67a662`
- `0x8222b3833902163ecaf5ab7424bafcb81bfc7f68034667deb4612ba622ceb2f8`

Callback deliveries on Ethereum Sepolia (`Released`, 0.001 ETH each):

- `0xfe56742f996332130a486c1006e2f0f53e0293badd8895b5d4db24ce37f424a6`
- `0x7a2e907cde6913f4ad9c741095377fc5acbe01a41d81ae81a9db202597671e73`
- `0x066189278a562292c3e69ff22295a06e49be6edaf601fbcc863ac0e91435ea02`

Result: `releaseCount = 3`, `totalReleased = 0.003 ETH`, schedule finished
and deactivated itself.

## Run it yourself

```bash
npm install
node lasna-faucet.mjs   # exchange 0.05 Sepolia ETH for lREACT
node deploy.mjs         # deploy scheduler + vault, wire them, create schedule #0
```

Contracts live in `src/` (`DripScheduler.sol`, `DripVault.sol`). Compile with
solc 0.8.29, optimizer 200 runs.

## Notes

- Both contracts are funded at deployment: the scheduler pays reactive-tx
  fees in lREACT, the vault pays callback fees in Sepolia ETH.
- `pay()` on both contracts only answers its authorized service provider
  (the system contract / the callback proxy), and both expose `coverDebt()`.
