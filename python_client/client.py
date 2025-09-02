"""Python client interacting with AttributeKeyRegistry.
Steps:
1. Connect to local Hardhat network (run `npx hardhat node`).
2. Fetch user attributes.
3. Use ToyABE to encrypt / decrypt.

This script assumes attribute names from on-chain mapping; since the contract only stores names
we fetch them by ID enumerating sequentially until gap (simple demo approach).
"""
import json
from dataclasses import dataclass
from typing import List
from web3 import Web3
from pathlib import Path
from abe import ToyABE, generate_attribute_secrets

ABI = json.loads('''[
  {"inputs":[],"stateMutability":"nonpayable","type":"constructor"},
  {"anonymous":false,"inputs":[{"indexed":true,"internalType":"uint256","name":"id","type":"uint256"},{"indexed":false,"internalType":"string","name":"name","type":"string"},{"indexed":false,"internalType":"string","name":"description","type":"string"}],"name":"AttributeCreated","type":"event"},
  {"anonymous":false,"inputs":[{"indexed":true,"internalType":"address","name":"user","type":"address"},{"indexed":true,"internalType":"uint256","name":"attributeId","type":"uint256"}],"name":"AttributeAssigned","type":"event"},
  {"anonymous":false,"inputs":[{"indexed":true,"internalType":"address","name":"user","type":"address"},{"indexed":true,"internalType":"uint256","name":"attributeId","type":"uint256"}],"name":"AttributeRevoked","type":"event"},
  {"inputs":[{"internalType":"address","name":"user","type":"address"}],"name":"getUserAttributes","outputs":[{"internalType":"uint256[]","name":"ids","type":"uint256[]"},{"internalType":"string[]","name":"names","type":"string[]"}],"stateMutability":"view","type":"function"},
  {"inputs":[],"name":"nextAttributeId","outputs":[{"internalType":"uint256","name":"","type":"uint256"}],"stateMutability":"view","type":"function"},
  {"inputs":[{"internalType":"uint256","name":"","type":"uint256"}],"name":"attributes","outputs":[{"internalType":"string","name":"name","type":"string"},{"internalType":"string","name":"description","type":"string"},{"internalType":"bool","name":"exists","type":"bool"}],"stateMutability":"view","type":"function"},
  {"inputs":[{"internalType":"address","name":"","type":"address"},{"internalType":"uint256","name":"","type":"uint256"}],"name":"hasAttribute","outputs":[{"internalType":"bool","name":"","type":"bool"}],"stateMutability":"view","type":"function"}
]''')

@dataclass
class Config:
    rpc: str
    contract_address: str
    user_address: str


def fetch_user_attributes(w3: Web3, cfg: Config) -> List[str]:
    c = w3.eth.contract(address=cfg.contract_address, abi=ABI)
    ids, names = c.functions.getUserAttributes(cfg.user_address).call()
    return names


def main():
    # Hard-coded demo values; adjust as needed.
    # Locate config relative to this script's directory to be robust to differing CWDs.
    cfg_path = Path(__file__).parent / "client_config.json"
    if not cfg_path.exists():
        raise SystemExit("Missing client_config.json")
    cfg_json = json.loads(cfg_path.read_text())
    cfg = Config(**cfg_json)
    w3 = Web3(Web3.HTTPProvider(cfg.rpc))
    attrs = fetch_user_attributes(w3, cfg)
    print("User attributes from chain:", attrs)

    # In real system, attribute secrets managed by authority; here we regenerate deterministically for demo.
    secrets_map = {name: name.encode().ljust(16, b'\0') for name in attrs}  # deterministic insecure
    abe = ToyABE(secrets_map)
    message = b"Sensitive dataset chunk"
    policy = [attrs]  # require all user attrs for demo
    ct = abe.encrypt(policy, message)
    blob = ToyABE.serialize(ct)
    print("Ciphertext:", blob)
    recovered = abe.decrypt(ToyABE.deserialize(blob), attrs)
    print("Recovered:", recovered)

if __name__ == "__main__":
    main()
