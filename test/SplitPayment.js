const { expect } = require("chai");
const { ethers } = require("hardhat");

describe("SplitPayment", function () {
  let owner, business, payer, primary, recipientA, recipientB, outsider, token, split;

  const ref = (s) => ethers.encodeBytes32String(s);

  beforeEach(async function () {
    [owner, business, payer, primary, recipientA, recipientB, outsider] = await ethers.getSigners();
    const Token = await ethers.getContractFactory("MockERC20");
    token = await Token.deploy();
    const Split = await ethers.getContractFactory("SplitPayment");
    split = await Split.deploy(owner.address);
    await split.setSupportedToken(await token.getAddress(), true);
    await token.mint(payer.address, ethers.parseUnits("1000", 6));
  });

  it("distributes percentage allocations and remainder", async function () {
    await split.connect(business).createSplitGroup("Marketplace", await token.getAddress(), primary.address, 0,
      [recipientA.address, recipientB.address], [3000, 2000]);
    const amount = ethers.parseUnits("100", 6);
    await token.connect(payer).approve(await split.getAddress(), amount);
    await split.connect(payer).pay(1, amount, ref("order-001"));
    expect(await token.balanceOf(recipientA.address)).to.equal(ethers.parseUnits("30", 6));
    expect(await token.balanceOf(recipientB.address)).to.equal(ethers.parseUnits("20", 6));
    expect(await token.balanceOf(primary.address)).to.equal(ethers.parseUnits("50", 6));
    expect(await token.balanceOf(await split.getAddress())).to.equal(0);
  });

  it("supports fixed allocations", async function () {
    await split.connect(business).createSplitGroup("Fixed", await token.getAddress(), primary.address, 1,
      [recipientA.address, recipientB.address],
      [ethers.parseUnits("15", 6), ethers.parseUnits("25", 6)]);
    const amount = ethers.parseUnits("100", 6);
    await token.connect(payer).approve(await split.getAddress(), amount);
    await split.connect(payer).pay(1, amount, ref("fixed-001"));
    expect(await token.balanceOf(recipientA.address)).to.equal(ethers.parseUnits("15", 6));
    expect(await token.balanceOf(recipientB.address)).to.equal(ethers.parseUnits("25", 6));
    expect(await token.balanceOf(primary.address)).to.equal(ethers.parseUnits("60", 6));
  });

  it("rejects percentage allocations above 100%", async function () {
    await expect(split.connect(business).createSplitGroup("Bad", await token.getAddress(), primary.address, 0,
      [recipientA.address, recipientB.address], [7000, 4000]))
      .to.be.revertedWith("SplitPayment: percentages exceed 100%");
  });

  it("restricts group management to its business", async function () {
    await split.connect(business).createSplitGroup("Group", await token.getAddress(), primary.address, 0,
      [recipientA.address], [1000]);
    await expect(split.connect(outsider).setSplitGroupStatus(1, false))
      .to.be.revertedWith("SplitPayment: not business");
  });

  it("prevents reusing a payment reference", async function () {
    await split.connect(business).createSplitGroup("Group", await token.getAddress(), primary.address, 0,
      [recipientA.address], [1000]);
    const amount = ethers.parseUnits("10", 6);
    await token.connect(payer).approve(await split.getAddress(), amount * 2n);
    await split.connect(payer).pay(1, amount, ref("duplicate-ref"));
    await expect(split.connect(payer).pay(1, amount, ref("duplicate-ref")))
      .to.be.revertedWith("SplitPayment: reference used");
  });

  it("reverts if fixed allocations exceed payment amount", async function () {
    await split.connect(business).createSplitGroup("Fixed", await token.getAddress(), primary.address, 1,
      [recipientA.address], [ethers.parseUnits("20", 6)]);
    const amount = ethers.parseUnits("10", 6);
    await token.connect(payer).approve(await split.getAddress(), amount);
    await expect(split.connect(payer).pay(1, amount, ref("too-small")))
      .to.be.revertedWith("SplitPayment: allocation exceeds payment");
  });

  it("allows the business to deactivate a group", async function () {
    await split.connect(business).createSplitGroup("Group", await token.getAddress(), primary.address, 0,
      [recipientA.address], [1000]);
    await split.connect(business).setSplitGroupStatus(1, false);
    const amount = ethers.parseUnits("10", 6);
    await token.connect(payer).approve(await split.getAddress(), amount);
    await expect(split.connect(payer).pay(1, amount, ref("inactive")))
      .to.be.revertedWith("SplitPayment: group inactive");
  });
});
