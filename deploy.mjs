import { ethers } from "ethers";
import fs from "fs";
const LASNA_RPC = "https://lasna-rpc.rnk.dev/";
const SEPOLIA_RPC = "https://ethereum-sepolia-rpc.publicnode.com";
const SEPOLIA_PROXY = "0xAa14d9Cd0f788Ca23d11805986C1d8bd035D23b4";
const pk = JSON.parse(fs.readFileSync("/home/hatch/workspace/wallets/giwa-work/work-wallet.json", "utf8")).privateKey;
const lasna = new ethers.JsonRpcProvider(LASNA_RPC);
const sep = new ethers.JsonRpcProvider(SEPOLIA_RPC);
const wLasna = new ethers.Wallet(pk, lasna);
const wSep = new ethers.Wallet(pk, sep);
const schedArt = JSON.parse(fs.readFileSync("build/DripScheduler.json", "utf8"));
const vaultArt = JSON.parse(fs.readFileSync("build/DripVault.json", "utf8"));

const schedFactory = new ethers.ContractFactory(schedArt.abi, schedArt.bytecode, wLasna);
const scheduler = await schedFactory.deploy({ value: ethers.parseEther("0.5") });
await scheduler.waitForDeployment();
const schedulerAddr = await scheduler.getAddress();
console.log("DripScheduler (Lasna):", schedulerAddr, "deploy tx:", scheduler.deploymentTransaction().hash);

const vaultFactory = new ethers.ContractFactory(vaultArt.abi, vaultArt.bytecode, wSep);
const vault = await vaultFactory.deploy(SEPOLIA_PROXY, schedulerAddr, { value: ethers.parseEther("0.05") });
await vault.waitForDeployment();
const vaultAddr = await vault.getAddress();
console.log("DripVault (Sepolia):", vaultAddr, "deploy tx:", vault.deploymentTransaction().hash);

let tx = await scheduler.setVault(vaultAddr);
await tx.wait();
console.log("setVault tx:", tx.hash);

tx = await scheduler.createSchedule(wLasna.address, ethers.parseEther("0.001"), 3, 3);
await tx.wait();
console.log("createSchedule tx:", tx.hash);

fs.writeFileSync("deployment.json", JSON.stringify({
  scheduler: schedulerAddr, schedulerDeployTx: scheduler.deploymentTransaction().hash,
  vault: vaultAddr, vaultDeployTx: vault.deploymentTransaction().hash,
  setVaultTx: tx.hash, beneficiary: wLasna.address
}, null, 2));
console.log("saved deployment.json");
