// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title AttributeKeyRegistry
 * @notice Stores user attributes and distributes per-attribute public params for ABE.
 * Off-chain: Python client derives encryption/decryption keys.
 * This contract does NOT perform cryptography; it only manages access policy metadata
 * and emits events so off-chain components can fetch attribute assignments.
 */
contract AttributeKeyRegistry {
    struct Attribute {
        string name;          // e.g. "ROLE:DOCTOR", "DEPT:RADIOLOGY"
        string description;   // human readable
        bool exists;
    }

    // attribute id counter
    uint256 public nextAttributeId = 1;

    // attributeId => Attribute
    mapping(uint256 => Attribute) public attributes;

    // user => attributeId => bool (assigned?)
    mapping(address => mapping(uint256 => bool)) public hasAttribute;

    // user => list of attributeIds (for enumeration)
    mapping(address => uint256[]) private userAttributeList;

    // attributeId => list of users (for enumeration)
    mapping(uint256 => address[]) private attributeHolders;

    address public owner;

    event AttributeCreated(uint256 indexed id, string name, string description);
    event AttributeAssigned(address indexed user, uint256 indexed attributeId);
    event AttributeRevoked(address indexed user, uint256 indexed attributeId);

    modifier onlyOwner() { require(msg.sender == owner, "NOT_OWNER"); _; }

    constructor() { owner = msg.sender; }

    function createAttribute(string calldata name, string calldata description) external onlyOwner returns (uint256 id) {
        id = nextAttributeId++;
        attributes[id] = Attribute({name: name, description: description, exists: true});
        emit AttributeCreated(id, name, description);
    }

    function assignAttribute(address user, uint256 attributeId) external onlyOwner {
        require(attributes[attributeId].exists, "ATTR_DNE");
        if (!hasAttribute[user][attributeId]) {
            hasAttribute[user][attributeId] = true;
            userAttributeList[user].push(attributeId);
            attributeHolders[attributeId].push(user);
            emit AttributeAssigned(user, attributeId);
        }
    }

    function revokeAttribute(address user, uint256 attributeId) external onlyOwner {
        require(hasAttribute[user][attributeId], "NOT_SET");
        hasAttribute[user][attributeId] = false;
        emit AttributeRevoked(user, attributeId);
        // NOTE: not removing from arrays for gas efficiency; off-chain client must filter.
    }

    function getUserAttributes(address user) external view returns (uint256[] memory ids, string[] memory names) {
        uint256[] memory all = userAttributeList[user];
        uint256 count;
        for (uint256 i; i < all.length; i++) if (hasAttribute[user][all[i]]) count++;
        ids = new uint256[](count);
        names = new string[](count);
        uint256 idx;
        for (uint256 i; i < all.length; i++) {
            uint256 aid = all[i];
            if (hasAttribute[user][aid]) {
                ids[idx] = aid;
                names[idx] = attributes[aid].name;
                idx++;
            }
        }
    }

    function listAttributeHolders(uint256 attributeId) external view returns (address[] memory users) {
        address[] memory all = attributeHolders[attributeId];
        uint256 count;
        for (uint256 i; i < all.length; i++) if (hasAttribute[all[i]][attributeId]) count++;
        users = new address[](count);
        uint256 idx;
        for (uint256 i; i < all.length; i++) {
            address u = all[i];
            if (hasAttribute[u][attributeId]) users[idx++] = u;
        }
    }
}
