const hre = require("hardhat");

async function main() {
  const [owner, user] = await hre.ethers.getSigners();
  const Factory = await hre.ethers.getContractFactory("AttributeKeyRegistry");
  const registry = await Factory.deploy();
  await registry.waitForDeployment();
  const addr = await registry.getAddress();
  console.log("AttributeKeyRegistry deployed at", addr);

  // Seed attributes
  await (await registry.createAttribute("ROLE:DOCTOR", "Doctor role" )).wait();
  await (await registry.createAttribute("DEPT:RAD", "Radiology dept" )).wait();
  await (await registry.createAttribute("ROLE:ADMIN", "Admin role" )).wait();

  // Assign first two attributes to user signer for demo
  await (await registry.assignAttribute(user.address, 1)).wait();
  await (await registry.assignAttribute(user.address, 2)).wait();

  console.log("Seed complete");
  console.log("CONTRACT=", addr);
  console.log("USER=", user.address);
}

main().catch((e) => { console.error(e); process.exitCode = 1; });
