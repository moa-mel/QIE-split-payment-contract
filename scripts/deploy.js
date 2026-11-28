const { ethers } = require("hardhat");

async function main() {
  const [deployer] = await ethers.getSigners();
  const contractOwner = process.env.CONTRACT_OWNER || deployer.address;
  console.log("Deployer:", deployer.address);
  const Factory = await ethers.getContractFactory("SplitPayment");
  const contract = await Factory.deploy(contractOwner);
  await contract.waitForDeployment();
  console.log("SplitPayment:", await contract.getAddress());
  console.log("Next: owner must allowlist the verified ERC-20 token.");
}
main().catch((error) => { console.error(error); process.exitCode = 1; });
