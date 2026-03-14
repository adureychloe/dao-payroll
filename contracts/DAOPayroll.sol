// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/utils/Counters.sol";

/**
 * @title DAOPayroll
 * @dev DAO 薪资管理系统
 */
contract DAOPayroll is AccessControl {
    using SafeERC20 for IERC20;
    using Counters for Counters.Counter;

    bytes32 public constant ADMIN_ROLE = keccak256("ADMIN_ROLE");
    bytes32 public constant PAYROLL_ROLE = keccak256("PAYROLL_ROLE");
    bytes32 public constant TREASURER_ROLE = keccak256("TREASURER_ROLE");

    // 支付周期
    enum PayPeriod {
        WEEKLY,
        BIWEEKLY,
        MONTHLY
    }

    // 员工结构
    struct Employee {
        address wallet;
        uint256 salary;
        address paymentToken;
        uint256 vestingDuration;
        uint256 cliffDuration;
        uint256 startTime;
        bool active;
        uint256 totalPaid;
        PayPeriod payPeriod;
    }

    // 支付记录
    struct Payment {
        uint256 id;
        address employee;
        uint256 amount;
        address token;
        uint256 timestamp;
        uint256 month;
    }

    // 状态变量
    mapping(address => Employee) public employees;
    address[] public employeeList;
    mapping(address => uint256) public pendingPayments;
    mapping(uint256 => bool) public processedMonths;
    mapping(address => Payment[]) public paymentHistory;

    Counters.Counter private _paymentId;

    // DAO 信息
    address public daoTreasury;
    string public daoName;

    // 事件
    event EmployeeAdded(
        address indexed wallet,
        uint256 salary,
        address paymentToken,
        PayPeriod payPeriod
    );
    event EmployeeRemoved(address indexed wallet);
    event SalaryUpdated(address indexed wallet, uint256 newSalary);
    event PayrollProcessed(uint256 indexed month, uint256 totalAmount);
    event SalaryClaimed(address indexed employee, uint256 amount);
    event FundsDeposited(address indexed token, uint256 amount);
    event EmergencyWithdraw(address indexed token, uint256 amount);

    constructor(
        address _admin,
        string memory _daoName,
        address _treasury
    ) {
        _grantRole(DEFAULT_ADMIN_ROLE, _admin);
        _grantRole(ADMIN_ROLE, _admin);
        _grantRole(PAYROLL_ROLE, _admin);
        _grantRole(TREASURER_ROLE, _admin);

        daoName = _daoName;
        daoTreasury = _treasury;
    }

    /**
     * @dev 添加员工
     */
    function addEmployee(
        address _wallet,
        uint256 _salary,
        address _paymentToken,
        uint256 _vestingDuration,
        uint256 _cliffDuration,
        PayPeriod _payPeriod
    ) external onlyRole(ADMIN_ROLE) {
        require(_wallet != address(0), "Invalid address");
        require(_salary > 0, "Invalid salary");
        require(!employees[_wallet].active, "Already employee");

        employees[_wallet] = Employee({
            wallet: _wallet,
            salary: _salary,
            paymentToken: _paymentToken,
            vestingDuration: _vestingDuration,
            cliffDuration: _cliffDuration,
            startTime: block.timestamp,
            active: true,
            totalPaid: 0,
            payPeriod: _payPeriod
        });

        employeeList.push(_wallet);

        emit EmployeeAdded(_wallet, _salary, _paymentToken, _payPeriod);
    }

    /**
     * @dev 移除员工
     */
    function removeEmployee(address _wallet) external onlyRole(ADMIN_ROLE) {
        require(employees[_wallet].active, "Not an employee");

        employees[_wallet].active = false;

        emit EmployeeRemoved(_wallet);
    }

    /**
     * @dev 更新薪资
     */
    function updateSalary(
        address _wallet,
        uint256 _newSalary
    ) external onlyRole(ADMIN_ROLE) {
        require(employees[_wallet].active, "Not an employee");
        require(_newSalary > 0, "Invalid salary");

        employees[_wallet].salary = _newSalary;

        emit SalaryUpdated(_wallet, _newSalary);
    }

    /**
     * @dev 处理薪资发放
     */
    function processPayroll(uint256 _month) external onlyRole(PAYROLL_ROLE) {
        require(!processedMonths[_month], "Month already processed");

        uint256 totalAmount = 0;

        for (uint256 i = 0; i < employeeList.length; i++) {
            Employee storage emp = employees[employeeList[i]];

            if (emp.active) {
                uint256 vested = calculateVested(emp);
                if (vested > 0) {
                    pendingPayments[emp.wallet] += vested;
                    totalAmount += vested;
                }
            }
        }

        processedMonths[_month] = true;

        emit PayrollProcessed(_month, totalAmount);
    }

    /**
     * @dev 领取薪资
     */
    function claimSalary() external {
        Employee storage emp = employees[msg.sender];
        require(emp.active, "Not an active employee");
        require(pendingPayments[msg.sender] > 0, "No pending payment");

        uint256 amount = pendingPayments[msg.sender];
        pendingPayments[msg.sender] = 0;
        emp.totalPaid += amount;

        // 记录支付
        _paymentId.increment();
        paymentHistory[msg.sender].push(Payment({
            id: _paymentId.current(),
            employee: msg.sender,
            amount: amount,
            token: emp.paymentToken,
            timestamp: block.timestamp,
            month: getCurrentMonth()
        }));

        // 转账
        IERC20(emp.paymentToken).safeTransfer(msg.sender, amount);

        emit SalaryClaimed(msg.sender, amount);
    }

    /**
     * @dev 计算 Vested 金额
     */
    function calculateVested(Employee storage _emp) public view returns (uint256) {
        uint256 elapsed = block.timestamp - _emp.startTime;

        // Cliff 期
        if (elapsed < _emp.cliffDuration) {
            return 0;
        }

        // 完全释放
        if (elapsed >= _emp.vestingDuration) {
            return _emp.salary;
        }

        // 线性释放
        return (_emp.salary * elapsed) / _emp.vestingDuration;
    }

    /**
     * @dev 充值资金
     */
    function depositFunds(
        address _token,
        uint256 _amount
    ) external onlyRole(TREASURER_ROLE) {
        IERC20(_token).safeTransferFrom(msg.sender, address(this), _amount);

        emit FundsDeposited(_token, _amount);
    }

    /**
     * @dev 紧急提取
     */
    function emergencyWithdraw(
        address _token,
        uint256 _amount
    ) external onlyRole(DEFAULT_ADMIN_ROLE) {
        IERC20(_token).safeTransfer(daoTreasury, _amount);

        emit EmergencyWithdraw(_token, _amount);
    }

    /**
     * @dev 获取员工列表
     */
    function getEmployeeList() external view returns (address[] memory) {
        return employeeList;
    }

    /**
     * @dev 获取员工数量
     */
    function getEmployeeCount() external view returns (uint256) {
        return employeeList.length;
    }

    /**
     * @dev 获取支付历史
     */
    function getPaymentHistory(
        address _employee
    ) external view returns (Payment[] memory) {
        return paymentHistory[_employee];
    }

    /**
     * @dev 获取待领取金额
     */
    function getPendingPayment(address _employee) external view returns (uint256) {
        return pendingPayments[_employee];
    }

    /**
     * @dev 获取当前月份
     */
    function getCurrentMonth() public view returns (uint256) {
        return (block.timestamp / 30 days) + 1;
    }

    // 管理函数
    function setDaoTreasury(address _treasury) external onlyRole(DEFAULT_ADMIN_ROLE) {
        daoTreasury = _treasury;
    }
}
