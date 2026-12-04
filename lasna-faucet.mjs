import { ethers } from "ethers";
import fs from "fs";
const SEPOLIA_RPC = "https://ethereum-sepolia-rpc.publicnode.com";
const LASNA_RPC = "https://lasna-rpc.rnk.dev/";
const FAUCET = "0x9b9BB25f1A81078C544C829c5EB7822d747Cf434";
const sep = new ethers.JsonRpcProvider(SEPOLIA_RPC);
const lasna = new ethers.JsonRpcProvider(LASNA_RPC);
const wallet = new ethers.Wallet(
  JSON.parse(fs.readFileSync("/home/hatch/workspace/wallets/giwa-work/work-wallet.json", "utf8")).privateKey,
  sep
);
console.log("wallet:", wallet.address);
console.log("sepolia ETH:", ethers.formatEther(await sep.getBalance(wallet.address)));
console.log("lasna lREACT before:", ethers.formatEther(await lasna.getBalance(wallet.address)));
const faucet = new ethers.Contract(FAUCET, ["function request(address) payable"], wallet);
const value = ethers.parseEther("0.05");
await faucet.request.staticCall(wallet.address, { value });
console.log("simulation OK");
const tx = await faucet.request(wallet.address, { value });
console.log("tx:", tx.hash);
const rc = await tx.wait();
console.log("status:", rc.status, "block:", rc.blockNumber);
for (let i = 0; i < 12; i++) {
  const b = await lasna.getBalance(wallet.address);
  console.log("lasna lREACT:", ethers.formatEther(b));
  if (b > 0n) break;
  await new Promise(r => setTimeout(r, 5000));
}
