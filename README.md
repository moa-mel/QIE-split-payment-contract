# Split Payment

Smart-contract starter for a Mono/Paystack-style multi-recipient payment splitting product on QIE.

## Included
- Business-owned reusable split groups
- Percentage splits in basis points (10,000 = 100%)
- Fixed token-unit allocations
- Primary recipient receives the unallocated remainder
- Owner-managed ERC-20 token allowlist
- Up to 50 recipients per group
- Group editing and activation/deactivation
- Globally unique payment references
- Atomic ERC-20 collection and distribution
- Reentrancy protection and SafeERC20

## Scope
This is the smart-contract foundation, not a complete hosted payment platform. It does not yet include the dashboard, business/subaccount onboarding, payment links, API/webhooks, fiat or Nigerian bank settlement, refunds, or an audit.

## Setup
Requires Node.js 18+.

```bash
npm install
cp .env.example .env
npm run compile
npm test
```

## Deploy
Put the deployer's private key in `.env` (never commit it).

```bash
npm run deploy:testnet
npm run deploy:qie
```

Network values currently configured:
- QIE Mainnet: chain ID 1990, `https://rpc1mainnet.qie.digital`
- QIE Testnet: chain ID 1983, `https://rpc1testnet.qie.digital`

Verify these values against current official QIE documentation before deployment.

## Enable a token
After deployment, the contract owner calls `setSupportedToken(tokenAddress, true)`.
Verify the exact token address and decimals from official QIE sources. No token address is hardcoded here.

## Create a percentage split
`createSplitGroup(name, token, primaryRecipient, 0, recipientWallets, basisPointShares)`

Example: `[3000, 2000]` gives recipients 30% and 20%; the primary recipient receives the remaining 50%.

## Create a fixed split
`createSplitGroup(name, token, primaryRecipient, 1, recipientWallets, fixedAmounts)`

Fixed amounts use the token's smallest unit. For a six-decimal token, 15 tokens is `15000000`.

## Take a payment
The payer first approves the contract:
`token.approve(splitPaymentAddress, amount)`

Then calls:
`pay(splitGroupId, amount, uniqueBytes32Reference)`

All transfers happen in the same transaction. If a transfer fails, the transaction reverts.

## Before mainnet
- Independently review/audit the contract.
- Verify QIE network details and the intended token contract.
- Test with the intended token on a test environment.
- Account for token decimals and rounding in the UI.
- Add application-level business verification, support, monitoring and dispute/refund workflows.
- Understand that the contract owner controls the token allowlist.
- The payment reference is unique across the whole contract deployment.

MIT License.
