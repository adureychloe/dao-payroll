# DAO Payroll

> 💰 DAO 薪资系统

**Decentralized Payroll Management for DAOs**

## 为什么需要 DAO Payroll？

- DAO 运营无统一薪资方案
- 多代币支付复杂
- Vesting 管理分散
- 税务报告困难
- 权限管理混乱

## 功能特性

- ✅ **多代币薪资** - ETH/USDC/DAO Token
- ✅ **自动 Vesting** - 线性/悬崖释放
- ✅ **定时发放** - 周薪/月薪
- ✅ **税务报告** - 自动生成
- ✅ **权限管理** - 角色控制
- ✅ **Gnosis Safe 集成** - 多签支付

## 快速开始

### 部署合约

```bash
npm install
npm run compile
npm run deploy
```

### 添加员工

```javascript
await payroll.addEmployee(
    employeeAddress,
    salaryAmount,      // 月薪
    paymentToken,      // USDC
    vestingDuration,   // 12 months
    cliffDuration      // 3 months
);
```

### 发放薪资

```javascript
await payroll.processPayroll(month);
```

## 架构

```
┌─────────────┐
│   DAO Admin │
└──────┬──────┘
       │
       ▼
┌──────────────────┐      ┌──────────────┐
│  DAO Payroll     │─────▶│  Gnosis Safe │
│   (合约)         │      │  (多签)      │
└────────┬─────────┘      └──────────────┘
         │
         ├──────────────┐
         ▼              ▼
┌─────────────┐  ┌─────────────┐
│  Employees  │  │   Vesting   │
│  (员工)     │  │   (释放)    │
└─────────────┘  └─────────────┘
```

## 合约架构

```
contracts/
├── DAOPayroll.sol       # 主合约
├── VestingWallet.sol    # Vesting 管理
├── TaxReporter.sol      # 税务报告
└── interfaces/
    └── IPayroll.sol
```

## 核心功能

### 1. 员工管理

```solidity
struct Employee {
    address wallet;
    uint256 salary;
    address paymentToken;
    uint256 vestingDuration;
    uint256 cliffDuration;
    uint256 startTime;
    bool active;
    uint256 totalPaid;
}
```

### 2. 添加员工

```solidity
function addEmployee(
    address _wallet,
    uint256 _salary,
    address _paymentToken,
    uint256 _vestingDuration,
    uint256 _cliffDuration
) external onlyRole(ADMIN_ROLE) {
    employees[_wallet] = Employee({
        wallet: _wallet,
        salary: _salary,
        paymentToken: _paymentToken,
        vestingDuration: _vestingDuration,
        cliffDuration: _cliffDuration,
        startTime: block.timestamp,
        active: true,
        totalPaid: 0
    });

    employeeList.push(_wallet);

    emit EmployeeAdded(_wallet, _salary, _paymentToken);
}
```

### 3. 处理薪资

```solidity
function processPayroll(uint256 _month) external onlyRole(PAYROLL_ROLE) {
    require(!processedMonths[_month], "Month already processed");

    uint256 totalRequired = 0;

    for (uint256 i = 0; i < employeeList.length; i++) {
        Employee storage emp = employees[employeeList[i]];

        if (emp.active) {
            // 计算可领取金额（考虑 vesting）
            uint256 vested = calculateVested(emp);

            if (vested > 0) {
                pendingPayments[emp.wallet] += vested;
                totalRequired += vested;
            }
        }
    }

    processedMonths[_month] = true;

    emit PayrollProcessed(_month, totalRequired);
}
```

### 4. 领取薪资

```solidity
function claimSalary() external {
    Employee storage emp = employees[msg.sender];
    require(emp.active, "Not an employee");
    require(pendingPayments[msg.sender] > 0, "No pending payment");

    uint256 amount = pendingPayments[msg.sender];
    pendingPayments[msg.sender] = 0;
    emp.totalPaid += amount;

    // 转账
    IERC20(emp.paymentToken).transfer(msg.sender, amount);

    emit SalaryClaimed(msg.sender, amount);
}
```

### 5. Vesting 计算

```solidity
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
```

## 角色权限

| 角色 | 权限 |
|------|------|
| ADMIN_ROLE | 添加/移除员工，修改薪资 |
| PAYROLL_ROLE | 处理薪资发放 |
| TREASURER_ROLE | 充值资金 |
| EMPLOYEE_ROLE | 领取薪资 |

## 薪资周期

- **周薪**: 每周一自动处理
- **月薪**: 每月 1 日自动处理
- **自定义**: DAO 可设置任意周期

## Vesting 模式

### 线性释放

```
|━━━━━━━━━━━━━━━━━━|
0%                100%
     按时间均匀释放
```

### 悬崖释放

```
|░░░░░|━━━━━━━━━━|
Cliff  开始释放
 3月      剩余9月
```

### 阶梯释放

```
|████|░░░░|████|░░░░|
25%  25%   25%   25%
```

## 税务报告

```solidity
function generateTaxReport(
    address _employee,
    uint256 _year
) external view returns (TaxReport memory) {
    return TaxReport({
        employee: _employee,
        year: _year,
        totalPaid: calculateYearlyTotal(_employee, _year),
        payments: getPaymentHistory(_employee, _year)
    });
}
```

## 前端功能

- 👥 员工管理
- 💸 薪资发放
- 📊 Vesting 查看
- 📋 税务报告
- 🔐 权限管理
- 📅 周期设置

## 技术栈

- **合约**: Solidity + Hardhat
- **多签**: Gnosis Safe
- **前端**: Next.js + wagmi
- **代币**: ERC20 兼容

## 黑客松信息

- **赛道**: DAO Tools / Infrastructure
- **创新点**: 多代币 + 自动 Vesting + 税务报告
- **演示**: 添加员工 → 处理薪资 → 领取

## 安全机制

- ✅ 多签支付
- ✅ 角色权限
- ✅ 重入保护
- ✅ 紧急暂停
- ✅ 审计

## License

MIT
