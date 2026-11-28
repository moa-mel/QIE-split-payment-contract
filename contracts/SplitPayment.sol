// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/utils/math/Math.sol";

contract SplitPayment is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    uint256 public constant BASIS_POINTS = 10_000;
    uint256 public constant MAX_RECIPIENTS = 50;

    enum SplitType { PERCENTAGE, FIXED }

    struct SplitGroup {
        uint256 id;
        address business;
        address token;
        address primaryRecipient;
        string name;
        SplitType splitType;
        bool active;
    }

    struct Recipient {
        address wallet;
        uint256 value;
    }

    uint256 public nextSplitGroupId = 1;
    mapping(uint256 => SplitGroup) public splitGroups;
    mapping(uint256 => Recipient[]) private _recipients;
    mapping(address => bool) public supportedTokens;
    mapping(bytes32 => bool) public processedReferences;

    event TokenSupportUpdated(address indexed token, bool supported);
    event SplitGroupCreated(uint256 indexed groupId, address indexed business, string name, SplitType splitType, address token, address primaryRecipient);
    event SplitGroupUpdated(uint256 indexed groupId);
    event SplitGroupStatusChanged(uint256 indexed groupId, bool active);
event PaymentDistributed(
    uint256 indexed groupId,
    address indexed payer,
    address indexed token,
    uint256 amount,
    bytes32 paymentReference
);
    event RecipientPaid(uint256 indexed groupId, address indexed recipient, uint256 amount);

    modifier onlyBusiness(uint256 groupId) {
        require(splitGroups[groupId].business == msg.sender, "SplitPayment: not business");
        _;
    }

    constructor(address initialOwner) Ownable(initialOwner) {
        require(initialOwner != address(0), "SplitPayment: zero owner");
    }

    function setSupportedToken(address token, bool supported) external onlyOwner {
        require(token != address(0), "SplitPayment: zero token");
        supportedTokens[token] = supported;
        emit TokenSupportUpdated(token, supported);
    }

    function createSplitGroup(
        string calldata name,
        address token,
        address primaryRecipient,
        SplitType splitType,
        address[] calldata wallets,
        uint256[] calldata values
    ) external returns (uint256 groupId) {
        require(bytes(name).length > 0, "SplitPayment: name required");
        require(supportedTokens[token], "SplitPayment: unsupported token");
        require(primaryRecipient != address(0), "SplitPayment: zero primary");
        _validateRecipients(primaryRecipient, splitType, wallets, values);

        groupId = nextSplitGroupId++;
        splitGroups[groupId] = SplitGroup({
            id: groupId,
            business: msg.sender,
            token: token,
            primaryRecipient: primaryRecipient,
            name: name,
            splitType: splitType,
            active: true
        });
        _storeRecipients(groupId, wallets, values);
        emit SplitGroupCreated(groupId, msg.sender, name, splitType, token, primaryRecipient);
    }

    // Token and split type are immutable; create a new group to change either.
    function updateSplitGroup(
        uint256 groupId,
        string calldata name,
        address primaryRecipient,
        address[] calldata wallets,
        uint256[] calldata values
    ) external onlyBusiness(groupId) {
        SplitGroup storage group = splitGroups[groupId];
        require(group.active, "SplitPayment: group inactive");
        require(bytes(name).length > 0, "SplitPayment: name required");
        require(primaryRecipient != address(0), "SplitPayment: zero primary");
        _validateRecipients(primaryRecipient, group.splitType, wallets, values);

        group.name = name;
        group.primaryRecipient = primaryRecipient;
        delete _recipients[groupId];
        _storeRecipients(groupId, wallets, values);
        emit SplitGroupUpdated(groupId);
    }

    function setSplitGroupStatus(uint256 groupId, bool active) external onlyBusiness(groupId) {
        splitGroups[groupId].active = active;
        emit SplitGroupStatusChanged(groupId, active);
    }

    /// @notice Payer approves this contract first, then calls pay().
    /// Payment collection and all recipient transfers are atomic.
    
    function pay(
    uint256 groupId,
    uint256 amount,
    bytes32 paymentReference
) external nonReentrant {
    SplitGroup storage group = splitGroups[groupId];

    require(group.business != address(0), "SplitPayment: group not found");
    require(group.active, "SplitPayment: group inactive");
    require(amount > 0, "SplitPayment: zero amount");
    require(paymentReference != bytes32(0), "SplitPayment: zero reference");
    require(
        !processedReferences[paymentReference],
        "SplitPayment: reference used"
    );

    Recipient[] storage list = _recipients[groupId];
    uint256 totalAllocated;

    for (uint256 i; i < list.length; ++i) {
        uint256 allocation = group.splitType == SplitType.PERCENTAGE
            ? Math.mulDiv(amount, list[i].value, BASIS_POINTS)
            : list[i].value;

        totalAllocated += allocation;
    }

    require(
        totalAllocated <= amount,
        "SplitPayment: allocation exceeds payment"
    );

    // Mark reference as processed before transfers.
    // If the transaction reverts, this change also reverts.
    processedReferences[paymentReference] = true;

    IERC20 token = IERC20(group.token);

    token.safeTransferFrom(msg.sender, address(this), amount);

    for (uint256 i; i < list.length; ++i) {
        uint256 allocation = group.splitType == SplitType.PERCENTAGE
            ? Math.mulDiv(amount, list[i].value, BASIS_POINTS)
            : list[i].value;

        if (allocation > 0) {
            token.safeTransfer(list[i].wallet, allocation);
            emit RecipientPaid(groupId, list[i].wallet, allocation);
        }
    }

    uint256 remainder = amount - totalAllocated;

    if (remainder > 0) {
        token.safeTransfer(group.primaryRecipient, remainder);
        emit RecipientPaid(groupId, group.primaryRecipient, remainder);
    }

    emit PaymentDistributed(
        groupId,
        msg.sender,
        group.token,
        amount,
        paymentReference
    );
}

    function getRecipients(uint256 groupId) external view returns (Recipient[] memory) {
        return _recipients[groupId];
    }

    function getSplitGroup(uint256 groupId)
        external view
        returns (SplitGroup memory group, Recipient[] memory groupRecipients)
    {
        return (splitGroups[groupId], _recipients[groupId]);
    }

    function _validateRecipients(
        address primaryRecipient,
        SplitType splitType,
        address[] calldata wallets,
        uint256[] calldata values
    ) internal pure {
        require(wallets.length > 0, "SplitPayment: recipients required");
        require(wallets.length <= MAX_RECIPIENTS, "SplitPayment: too many recipients");
        require(wallets.length == values.length, "SplitPayment: length mismatch");

        uint256 total;
        for (uint256 i; i < wallets.length; ++i) {
            require(wallets[i] != address(0), "SplitPayment: zero recipient");
            require(wallets[i] != primaryRecipient, "SplitPayment: primary duplicated");
            require(values[i] > 0, "SplitPayment: zero allocation");
            for (uint256 j; j < i; ++j) {
                require(wallets[i] != wallets[j], "SplitPayment: duplicate recipient");
            }
            total += values[i];
        }
        if (splitType == SplitType.PERCENTAGE) {
            require(total <= BASIS_POINTS, "SplitPayment: percentages exceed 100%");
        }
    }

    function _storeRecipients(uint256 groupId, address[] calldata wallets, uint256[] calldata values) internal {
        for (uint256 i; i < wallets.length; ++i) {
            _recipients[groupId].push(Recipient(wallets[i], values[i]));
        }
    }
}
