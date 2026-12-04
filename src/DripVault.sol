// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

interface IPayableOmni {
    function debt(address contract_) external view returns (uint256);
}

/// @title DripVault — destination-chain vault for DripScheduler callbacks.
/// @notice Holds Sepolia ETH and releases one drip per authenticated callback
/// from the DripScheduler reactive contract on Reactive Lasna.
contract DripVault {
    address public immutable callbackProxy;
    address public immutable callbackSender;
    address public owner;
    uint256 public totalReleased;
    uint256 public releaseCount;

    event Released(uint256 indexed scheduleId, address indexed beneficiary, uint256 amount);
    event Funded(address indexed from, uint256 amount);

    modifier onlyServiceProvider() {
        require(msg.sender == callbackProxy, "not proxy");
        _;
    }

    modifier onlyCallbackSender(address reactive_) {
        require(reactive_ == callbackSender, "not authorized sender");
        _;
    }

    modifier onlyOwner() {
        require(msg.sender == owner, "not owner");
        _;
    }

    constructor(address callbackProxy_, address callbackSender_) payable {
        callbackProxy = callbackProxy_;
        callbackSender = callbackSender_;
        owner = msg.sender;
    }

    receive() external payable {
        emit Funded(msg.sender, msg.value);
    }

    /// @notice Called by the callback proxy to collect callback fees.
    function pay(uint256 amount) external onlyServiceProvider {
        require(address(this).balance >= amount, "insufficient funds");
        if (amount > 0) {
            (bool ok, ) = payable(msg.sender).call{value: amount}(new bytes(0));
            require(ok, "transfer failed");
        }
    }

    function coverDebt() external {
        uint256 amount = IPayableOmni(callbackProxy).debt(address(this));
        if (amount > 0) {
            require(address(this).balance >= amount, "insufficient funds");
            (bool ok, ) = payable(callbackProxy).call{value: amount}(new bytes(0));
            require(ok, "transfer failed");
        }
    }

    function release(address reactive_, uint256 scheduleId, address beneficiary, uint256 amount)
        external
        onlyServiceProvider
        onlyCallbackSender(reactive_)
    {
        require(beneficiary != address(0), "zero beneficiary");
        require(address(this).balance >= amount, "insufficient vault balance");
        totalReleased += amount;
        releaseCount += 1;
        (bool ok, ) = payable(beneficiary).call{value: amount}(new bytes(0));
        require(ok, "transfer failed");
        emit Released(scheduleId, beneficiary, amount);
    }

    function withdraw(uint256 amount) external onlyOwner {
        require(address(this).balance >= amount, "insufficient funds");
        (bool ok, ) = payable(owner).call{value: amount}(new bytes(0));
        require(ok, "transfer failed");
    }
}
