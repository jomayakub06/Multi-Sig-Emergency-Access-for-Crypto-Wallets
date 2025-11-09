# 🔐 Multi-Sig Emergency Access for Crypto Wallets

> Trusted guardians can trigger recovery access after set delays or proof 🛡️

## 🌟 Overview

This smart contract provides a secure multi-signature emergency access system for crypto wallets. When wallet owners lose access, trusted guardians can initiate a recovery process with built-in time delays and confirmation requirements.

## ✨ Features

- 🔒 **Secure Multi-Sig Wallets**: Create wallets with customizable confirmation requirements
- 👥 **Guardian Management**: Add/remove trusted guardians who can initiate recovery
- ⏰ **Time-Delayed Recovery**: Configurable delay periods before recovery can be executed
- ✅ **Confirmation System**: Multiple guardians must confirm recovery requests
- 💰 **Balance Management**: Deposit and withdraw STX tokens securely
- 🔐 **Lock Mechanism**: Automatic wallet locking during recovery process

## 🚀 Quick Start

### Creating a Wallet

```clarity
;; Create a wallet requiring 2 confirmations with 144 blocks delay (~24 hours)
(contract-call? .Multi-Sig-Emergency-Access-for-Crypto create-wallet u2 u144)
```

### Adding Guardians

```clarity
;; Add a trusted guardian to wallet ID 1
(contract-call? .Multi-Sig-Emergency-Access-for-Crypto add-guardian u1 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

### Depositing Funds

```clarity
;; Deposit 1000000 microSTX to wallet ID 1
(contract-call? .Multi-Sig-Emergency-Access-for-Crypto deposit u1 u1000000)
```

## 🔄 Recovery Process

### 1. Initiate Recovery 🚨
Guardian calls `initiate-recovery` to start the process:
```clarity
(contract-call? .Multi-Sig-Emergency-Access-for-Crypto initiate-recovery u1)
```

### 2. Confirm Recovery ✋
Required number of guardians confirm:
```clarity
(contract-call? .Multi-Sig-Emergency-Access-for-Crypto confirm-recovery u1)
```

### 3. Execute Recovery 🔓
After delay period, execute recovery:
```clarity
(contract-call? .Multi-Sig-Emergency-Access-for-Crypto execute-recovery u1 'SP1GUARDIAN1...)
```

## 📋 Available Functions

### 👤 Owner Functions
- `create-wallet(required-confirmations, recovery-delay)` - Create new wallet
- `add-guardian(wallet-id, guardian)` - Add trusted guardian
- `remove-guardian(wallet-id, guardian)` - Remove guardian
- `deposit(wallet-id, amount)` - Deposit STX
- `withdraw(wallet-id, amount, recipient)` - Withdraw STX

### 🛡️ Guardian Functions  
- `initiate-recovery(wallet-id)` - Start recovery process
- `confirm-recovery(wallet-id)` - Confirm recovery request
- `execute-recovery(wallet-id, new-owner)` - Complete recovery

### 📊 Read-Only Functions
- `get-wallet-info(wallet-id)` - Get wallet details
- `is-guardian(wallet-id, guardian)` - Check guardian status
- `get-recovery-status(wallet-id)` - Get recovery information

## ⚠️ Error Codes

| Code | Description |
|------|-------------|
| u100 | Owner only |
| u101 | Not authorized |
| u102 | Invalid guardian |
| u103 | Recovery not active |
| u104 | Delay not met |
| u105 | Already recovered |
| u106 | Insufficient confirmations |
| u107 | Wallet not found |
| u108 | Guardian already exists |
| u109 | Insufficient balance |

## 🔧 Development

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Basic understanding of Clarity smart contracts

### Testing
```bash
clarinet test
```

### Deployment
```bash
clarinet deploy
```

## 🔒 Security Considerations

- ⚡ **Time Delays**: Configure appropriate recovery delays based on security needs
- 👥 **Guardian Selection**: Choose trustworthy guardians and distribute geographically
- 🔄 **Regular Reviews**: Periodically review and update guardian lists
- 📱 **Multi-Channel Communication**: Establish multiple communication channels with guardians

## 📄 License

MIT License - see LICENSE file for details.

## 🤝 Contributing

1. Fork the repository
2. Create your feature branch
3. Commit your changes
4. Push to the branch
5. Create a Pull Request

---

**⚠️ Disclaimer**: This is experimental software. Use at your own risk and audit thoroughly before mainnet deployment.
