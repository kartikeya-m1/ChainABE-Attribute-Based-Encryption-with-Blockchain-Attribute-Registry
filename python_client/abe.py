"""
Simplified Attribute-Based Encryption (toy) for demonstration.
THIS IS NOT SECURE. It simulates CP-ABE style policies using symmetric keys.
Real ABE libraries (e.g., charm-crypto) are heavier; here we show architecture only.

Concept:
- Each attribute has a randomly generated per-attribute secret (KEK piece) stored locally (NOT on-chain).
- A data encryption key (DEK) is generated per message.
- Policy is an OR-of-ANDs (DNF). Example: (ROLE:DOCTOR AND DEPT:RAD) OR (ROLE:ADMIN)
- We encrypt DEK under each AND clause by hashing the concatenated attribute secrets.
- Ciphertext holds: policy clauses, encrypted DEK blobs, and AES-GCM encrypted payload.

Off-chain trust: On-chain contract only asserts which addresses have which attribute IDs.
Mapping attribute IDs -> attribute names must be consistent across chain & client.
"""
import json
import os
import secrets
import hashlib
from dataclasses import dataclass
from typing import List, Dict, Tuple
from Crypto.Cipher import AES

@dataclass
class Ciphertext:
    clauses: List[List[str]]  # DNF clauses
    encrypted_deks: List[bytes]
    nonce: bytes
    tag: bytes
    payload: bytes

class ToyABE:
    def __init__(self, attribute_secrets: Dict[str, bytes]):
        # attribute name -> secret bytes
        self.attribute_secrets = attribute_secrets

    @staticmethod
    def derive_clause_key(attr_names: List[str], attribute_secrets: Dict[str, bytes]) -> bytes:
        h = hashlib.sha256()
        for name in sorted(attr_names):
            secret = attribute_secrets.get(name)
            if secret is None:
                return b""  # cannot satisfy
            h.update(name.encode())
            h.update(secret)
        return h.digest()

    def encrypt(self, policy_dnf: List[List[str]], plaintext: bytes) -> Ciphertext:
        dek = secrets.token_bytes(32)
        encrypted_deks = []
        for clause in policy_dnf:
            clause_key = self.derive_clause_key(clause, self.attribute_secrets)
            if not clause_key:
                # still produce placeholder to avoid leaking satisfiable clauses
                encrypted_deks.append(b"\x00")
                continue
            # derive AES key for wrapping
            wrap_key = hashlib.sha256(b"WRAP" + clause_key).digest()
            xorc = bytes(a ^ b for a, b in zip(dek, wrap_key[:32]))
            encrypted_deks.append(xorc)
        # pick random clause index for actual encryption to avoid leak? (Simplified: just normal payload enc)
        nonce = secrets.token_bytes(12)
        cipher = AES.new(dek, AES.MODE_GCM, nonce=nonce)
        ct, tag = cipher.encrypt_and_digest(plaintext)
        return Ciphertext(policy_dnf, encrypted_deks, nonce, tag, ct)

    def decrypt(self, ct: Ciphertext, user_attributes: List[str]) -> bytes:
        user_set = set(user_attributes)
        for clause, wrapped in zip(ct.clauses, ct.encrypted_deks):
            if not set(clause).issubset(user_set):
                continue  # cannot satisfy
            clause_key = self.derive_clause_key(clause, self.attribute_secrets)
            if not clause_key:
                continue
            wrap_key = hashlib.sha256(b"WRAP" + clause_key).digest()
            dek = bytes(a ^ b for a, b in zip(wrapped, wrap_key[:32]))
            # attempt decrypt
            try:
                cipher = AES.new(dek, AES.MODE_GCM, nonce=ct.nonce)
                pt = cipher.decrypt_and_verify(ct.payload, ct.tag)
                return pt
            except Exception:
                continue
        raise ValueError("Unable to satisfy policy with provided attributes")

    @staticmethod
    def serialize(ct: Ciphertext) -> str:
        return json.dumps({
            'clauses': ct.clauses,
            'encrypted_deks': [c.hex() for c in ct.encrypted_deks],
            'nonce': ct.nonce.hex(),
            'tag': ct.tag.hex(),
            'payload': ct.payload.hex()
        })

    @staticmethod
    def deserialize(data: str) -> Ciphertext:
        o = json.loads(data)
        return Ciphertext(
            clauses=o['clauses'],
            encrypted_deks=[bytes.fromhex(x) for x in o['encrypted_deks']],
            nonce=bytes.fromhex(o['nonce']),
            tag=bytes.fromhex(o['tag']),
            payload=bytes.fromhex(o['payload'])
        )


def generate_attribute_secrets(attribute_names: List[str]) -> Dict[str, bytes]:
    return {name: secrets.token_bytes(16) for name in attribute_names}


def demo():
    attrs = ["ROLE:DOCTOR", "DEPT:RAD", "ROLE:ADMIN"]
    secrets_map = generate_attribute_secrets(attrs)
    abe = ToyABE(secrets_map)
    policy = [["ROLE:DOCTOR", "DEPT:RAD"], ["ROLE:ADMIN"]]
    plaintext = b"Patient record: Alice, MRI results..."
    ct = abe.encrypt(policy, plaintext)
    blob = ToyABE.serialize(ct)
    print("Ciphertext JSON:", blob)

    # Doctor w/ dept
    user_attrs = ["ROLE:DOCTOR", "DEPT:RAD"]
    pt = abe.decrypt(ToyABE.deserialize(blob), user_attrs)
    print("Decrypted (doctor):", pt)

    # Admin only
    user_attrs2 = ["ROLE:ADMIN"]
    pt2 = abe.decrypt(ToyABE.deserialize(blob), user_attrs2)
    print("Decrypted (admin):", pt2)

if __name__ == "__main__":
    demo()
