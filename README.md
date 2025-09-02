# On-Chain Attribute Gated Data (Toy ABE)

This project demonstrates using a Solidity contract to manage user attributes which gate access to encrypted off-chain data using a (toy) Attribute-Based Encryption style approach.

## Components

- `contracts/AttributeKeyRegistry.sol` — Minimal registry for attributes and assignments (no on-chain heavy crypto).
- `python_client/` — Toy CP-ABE style simulation using symmetric primitives (NOT secure, educational only).
- Hardhat project for local chain deployment & testing.

## High-Level Flow
1. Deploy `AttributeKeyRegistry` to local Hardhat chain.
2. Owner creates attributes (e.g., ROLE:DOCTOR, DEPT:RAD, ROLE:ADMIN).
3. Owner assigns attributes to user addresses.
4. Off-chain service fetches attributes for a user and forms an encryption policy.
5. Data encrypted under policy; only users whose attribute set satisfies a clause can decrypt (given attribute secrets distributed off-chain by authority).

## Setup (Windows PowerShell)

Install Node deps:
```
npm install
```
Compile & test:
```
npx hardhat compile
npx hardhat test
```
Run local node (separate terminal):
```
npx hardhat node
```
Deploy (in another terminal):
```
npx hardhat run --network localhost scripts/deploy.js
```
Record deployed address.

## Interact (Assign attributes)
Example task in Hardhat console:
```
npx hardhat console --network localhost
const reg = await ethers.getContractAt("AttributeKeyRegistry", "<DEPLOYED_ADDRESS>");
(await reg.createAttribute("ROLE:DOCTOR","Doctor"));
(await reg.createAttribute("DEPT:RAD","Radiology"));
(await reg.createAttribute("ROLE:ADMIN","Admin"));
// assign to an account (use accounts[1])
const accounts = await ethers.getSigners();
(await reg.assignAttribute(accounts[1].address, 1));
(await reg.assignAttribute(accounts[1].address, 2));
```

## Python Client
```
cd python_client
py -m venv .venv
. .venv/Scripts/Activate.ps1
pip install -r requirements.txt
```
Create `python_client/client_config.json`:
```json
{
  "rpc": "http://127.0.0.1:8545",
  "contract_address": "<DEPLOYED_ADDRESS>",
  "user_address": "<USER_ACCOUNT_ADDRESS>"
}
```
Run:
```
python client.py
```

## Security Notes
- Toy ABE is NOT cryptographically sound; do not use in production.
- Real ABE would use pairing-based crypto (e.g., CP-ABE via charm-crypto) and proper key issuance.
- On-chain contract only holds attribute metadata; secrets must be distributed securely off-chain.

## Extending
- Replace toy scheme with real CP-ABE library.
- Add revocation by versioning attribute secrets.
- Off-chain attribute authority microservice for key issuance & rotation.
- On-chain events indexing to push updates to clients.
