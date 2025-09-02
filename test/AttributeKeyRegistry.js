const { expect } = require("chai");
const { ethers } = require("hardhat");

describe("AttributeKeyRegistry", function () {
  it("creates and assigns attributes", async () => {
    const [owner, user] = await ethers.getSigners();
    const Factory = await ethers.getContractFactory("AttributeKeyRegistry");
    const registry = await Factory.deploy();
    await registry.waitForDeployment();

  await registry.createAttribute("ROLE:DOCTOR", "Doctor role");
  const nextId = await registry.nextAttributeId();
  const id = nextId - 1n; // created attribute id

    await registry.assignAttribute(user.address, id);
    const has = await registry.hasAttribute(user.address, id);
    expect(has).to.equal(true);
  });
});
