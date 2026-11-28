require("@nomicfoundation/hardhat-toolbox");
require("dotenv").config();

const accounts = process.env.DEPLOYER_PRIVATE_KEY ? [process.env.DEPLOYER_PRIVATE_KEY] : [];

module.exports = {
  solidity: {
    version: "0.8.24",
    settings: { optimizer: { enabled: true, runs: 200 } }
  },
  networks: {
    qieMainnet: {
      url: process.env.QIE_RPC_URL || "https://rpc1mainnet.qie.digital",
      chainId: 1990,
      accounts
    },
    qieTestnet: {
      url: "https://rpc4testnet.qie.digital",
      chainId: 1983,
      accounts: process.env.DEPLOYER_PRIVATE_KEY
        ? [process.env.DEPLOYER_PRIVATE_KEY]
        : [],
    },
  }
};
