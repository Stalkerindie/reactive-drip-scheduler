// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

interface ISystemContractOmni {
    struct CallbackConfiguration_V_1_0 {
        uint256 chainId;
        address recipient;
        uint64 gasLimit;
        bytes payload;
    }
    function subscribe(uint256 chainId_, address contract_, uint256 topic0_, uint256 topic1_, uint256 topic2_, uint256 topic3_) external;
    function unsubscribe(uint256 chainId_, address contract_, uint256 topic0_, uint256 topic1_, uint256 topic2_, uint256 topic3_) external;
    function requestCallbackV_1_0(CallbackConfiguration_V_1_0 memory config_) external;
    function debt(address contract_) external view returns (uint256);
}

struct LogRecord {
    uint256 chainId;
    address contractAddress;
    uint256 topic0;
    uint256 topic1;
    uint256 topic2;
    uint256 topic3;
    bytes data;
    uint256 blockNumber;
    uint256 opCode;
    uint256 blockHash;
    uint256 txHash;
    uint256 logIndex;
}

/// @title DripScheduler — set-it-and-forget-it recurring drip payments.
/// @notice A reactive contract on Reactive Lasna. The owner creates a drip
/// schedule once; network Cron ticks drive react(), which requests a callback
/// to the DripVault on Ethereum Sepolia that releases each drip. No keeper
/// bot, no polling: the schedule runs itself until its payments run out.
contract DripScheduler {
    ISystemContractOmni internal constant SYSTEM =
        ISystemContractOmni(payable(0x8888888888888888888888888888888888888888));
    uint256 internal constant REACTIVE_IGNORE =
        0xa65f96fc951c35ead38878e0f0b7a3c744a6f5ccc1476b313353ce31712313ad;
    address internal constant LEGACY_SYSTEM_ADDR = 0x0000000000000000000000000000000000fffFfF;
    uint256 internal constant CRON10_TOPIC_0 =
        0x04463f7c1651e6b9774d7f85c85bb94654e3c46ca79b0c16fb16d4183307b687;
    uint256 internal constant SEPOLIA_CHAIN_ID = 11155111;
    uint64 internal constant CALLBACK_GAS_LIMIT = 1000000;

    address public owner;
    address public vault;
    uint256 public nextScheduleId;

    struct Schedule {
        address beneficiary;
        uint256 amount;
        uint256 intervalTicks;
        uint256 ticksUntilDue;
        uint256 paymentsLeft;
        bool active;
    }

    mapping(uint256 => Schedule) public schedules;

    event ScheduleCreated(uint256 indexed id, address indexed beneficiary, uint256 amount, uint256 intervalTicks, uint256 payments);
    event DripTriggered(uint256 indexed id, address indexed beneficiary, uint256 amount, uint256 paymentsLeft);
    event ScheduleFinished(uint256 indexed id);

    modifier onlyOwner() {
        require(msg.sender == owner, "not owner");
        _;
    }

    modifier onlySystem() {
        require(msg.sender == address(SYSTEM), "not system");
        _;
    }

    constructor() payable {
        owner = msg.sender;
        SYSTEM.subscribe(
            block.chainid,
            LEGACY_SYSTEM_ADDR,
            CRON10_TOPIC_0,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE
        );
    }

    receive() external payable {}

    /// @notice Called by the system contract to collect reactive-tx fees.
    function pay(uint256 amount) external onlySystem {
        require(address(this).balance >= amount, "insufficient funds");
        if (amount > 0) {
            (bool ok, ) = payable(msg.sender).call{value: amount}(new bytes(0));
            require(ok, "transfer failed");
        }
    }

    function coverDebt() external {
        uint256 amount = SYSTEM.debt(address(this));
        if (amount > 0) {
            require(address(this).balance >= amount, "insufficient funds");
            (bool ok, ) = payable(address(SYSTEM)).call{value: amount}(new bytes(0));
            require(ok, "transfer failed");
        }
    }

    function setVault(address vault_) external onlyOwner {
        vault = vault_;
    }

    function createSchedule(address beneficiary, uint256 amount, uint256 intervalTicks, uint256 payments)
        external
        onlyOwner
        returns (uint256 id)
    {
        require(beneficiary != address(0), "zero beneficiary");
        require(amount > 0 && intervalTicks > 0 && payments > 0, "bad params");
        id = nextScheduleId++;
        schedules[id] = Schedule(beneficiary, amount, intervalTicks, intervalTicks, payments, true);
        emit ScheduleCreated(id, beneficiary, amount, intervalTicks, payments);
    }

    function cancelSchedule(uint256 id) external onlyOwner {
        schedules[id].active = false;
        emit ScheduleFinished(id);
    }

    function react(LogRecord memory log_) external onlySystem {
        if (log_.topic0 != CRON10_TOPIC_0) return;
        if (vault == address(0)) return;
        for (uint256 id = 0; id < nextScheduleId; id++) {
            Schedule storage s = schedules[id];
            if (!s.active) continue;
            if (s.ticksUntilDue > 1) {
                s.ticksUntilDue -= 1;
                continue;
            }
            s.ticksUntilDue = s.intervalTicks;
            s.paymentsLeft -= 1;
            if (s.paymentsLeft == 0) {
                s.active = false;
                emit ScheduleFinished(id);
            }
            emit DripTriggered(id, s.beneficiary, s.amount, s.paymentsLeft);
            bytes memory payload = abi.encodeWithSignature(
                "release(address,uint256,address,uint256)",
                address(0),
                id,
                s.beneficiary,
                s.amount
            );
            SYSTEM.requestCallbackV_1_0(
                ISystemContractOmni.CallbackConfiguration_V_1_0({
                    chainId: SEPOLIA_CHAIN_ID,
                    recipient: vault,
                    gasLimit: CALLBACK_GAS_LIMIT,
                    payload: payload
                })
            );
        }
    }
}
