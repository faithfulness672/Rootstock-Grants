#  Rootstock Grants

> **On-chain, milestone-based grants platform built on the Stacks blockchain — secured by Bitcoin.**

Rootstock Grants empowers communities to fund builders transparently. Proposals are voted on by token holders, approved grants are locked in escrow, and funds are released incrementally only when independent reviewers verify milestone completion.

---

##  Features

- **On-chain proposals** — Submit grant proposals with title, description, requested amount, and up to 10 milestones
- **Token-holder voting** — Community votes yes/no during a configurable voting window (~10 days)
- **Quorum-based approval** — Proposals require a minimum threshold of yes-votes and a majority to pass
- **Escrow-backed treasury** — Approved funds are locked in the contract until milestones are verified
- **Milestone disbursement** — Funds release incrementally as reviewers approve each completed milestone
- **Multi-reviewer approval** — 2-of-N reviewer signatures required to release funds per milestone
- **Proposer proof submission** — Grantees submit verifiable proof (URL) for each milestone
- **Cancellation support** — Proposers or the owner can cancel active/approved proposals

---

##  Architecture
```
┌─────────────────────────────────────────────────────────────┐
│                    rootstock-grants.clar                    │
│                                                             │
│   Treasury Pool          Proposal Registry                  │
│   ┌───────────┐          ┌──────────────────┐               │
│   │ STX Escrow│          │ Proposals (map)  │               │
│   └───────────┘          │ Milestones (map) │               │
│                          │ Votes (map)      │               │
│   Governance             └──────────────────┘               │
│   ┌───────────┐                                             │
│   │ Reviewers │◄── 2-of-N approval to release funds        │
│   └───────────┘                                             │
└─────────────────────────────────────────────────────────────┘
```

### Proposal Lifecycle
```
submit-proposal()
      │
      ▼
   [active]  ──── cast-vote() ────►  finalize-vote()
                                          │
                          ┌───────────────┴───────────────┐
                          ▼                               ▼
                      [approved]                     [rejected]
                          │
          ┌───────────────┘
          │  submit-milestone-completion()  →  approve-milestone() x2
          │                                         │
          ▼                                         ▼
    milestone N                              STX released
          │                                         │
          └──── all milestones done ──────► [completed]
```

---

##  Project Structure
```
rootstock-grants/
├── contracts/
│   └── rootstock-grants.clar
├── tests/
│   └── rootstock-grants_test.ts
├── Clarinet.toml
└── README.md
```

---

##  Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v1.7+
- [Deno](https://deno.land/) v1.28+

### Install Clarinet
```bash
brew install clarinet
```

### Clone & Setup
```bash
git clone https://github.com/faithfulness672/Rootstock-Grants.git
cd rootstock-grants
```

### Check Contract
```bash
clarinet check
```

### Run Tests
```bash
clarinet test
```

### Launch Console
```bash
clarinet console
```

---

##  Contract Reference

### Public Functions

| Function | Description |
|---|---|
| `fund-treasury (amount)` | Deposit STX into the grants pool |
| `submit-proposal (title desc amount milestone-amounts milestone-descs)` | Create a new grant proposal |
| `cast-vote (proposal-id vote)` | Vote yes/no on an active proposal |
| `finalize-vote (proposal-id)` | Settle vote after voting period ends |
| `submit-milestone-completion (proposal-id index proof-url)` | Proposer submits milestone proof |
| `approve-milestone (proposal-id index)` | Reviewer approves milestone (2 needed to release funds) |
| `cancel-proposal (proposal-id)` | Cancel an active or approved proposal |
| `add-reviewer (reviewer)` | Owner adds a reviewer |
| `remove-reviewer (reviewer)` | Owner removes a reviewer |
| `withdraw-treasury (amount recipient)` | Owner withdraws excess treasury |

### Read-only Functions

| Function | Returns |
|---|---|
| `get-proposal (id)` | Full proposal data |
| `get-milestone (proposal-id index)` | Milestone data |
| `get-vote (proposal-id voter)` | How a voter voted |
| `get-treasury-balance` | Current treasury in microSTX |
| `get-total-disbursed` | Lifetime disbursed amount |
| `get-proposal-count` | Total proposals submitted |
| `is-reviewer (addr)` | Whether an address is a reviewer |
| `is-voting-open (proposal-id)` | Whether voting is still live |

### Error Codes

| Code | Constant | Meaning |
|---|---|---|
| u100 | `ERR-NOT-AUTHORIZED` | Caller lacks permission |
| u101 | `ERR-PROPOSAL-NOT-FOUND` | Proposal ID doesn't exist |
| u102 | `ERR-PROPOSAL-NOT-ACTIVE` | Proposal isn't in active state |
| u103 | `ERR-ALREADY-VOTED` | Voter already cast a vote |
| u104 | `ERR-VOTING-CLOSED` | Voting period has ended |
| u105 | `ERR-VOTING-OPEN` | Cannot finalize while voting is open |
| u106 | `ERR-INSUFFICIENT-FUNDS` | Treasury balance too low |
| u107 | `ERR-MILESTONE-NOT-FOUND` | Milestone index invalid |
| u108 | `ERR-MILESTONE-ALREADY-DONE` | Milestone already approved |
| u109 | `ERR-PROPOSAL-NOT-APPROVED` | Proposal hasn't passed vote |
| u110 | `ERR-INVALID-AMOUNT` | Amount out of range or mismatched |
| u111 | `ERR-INVALID-MILESTONES` | Milestone count/lengths invalid |
| u112 | `ERR-TRANSFER-FAILED` | STX transfer failed |
| u113 | `ERR-ALREADY-REVIEWER` | Address is already a reviewer |
| u114 | `ERR-NOT-REVIEWER` | Address is not a reviewer |
| u115 | `ERR-QUORUM-NOT-MET` | Insufficient yes-votes |

---

##  Governance Parameters

| Parameter | Value | Description |
|---|---|---|
| `VOTING-PERIOD-BLOCKS` | 1440 | ~10 days of voting |
| `QUORUM-THRESHOLD` | 3 | Minimum yes-votes to approve |
| `MAX-MILESTONES` | 10 | Max milestones per proposal |
| `MIN-GRANT-AMOUNT` | 1,000,000 µSTX | 1 STX minimum |
| `MAX-GRANT-AMOUNT` | 1,000,000,000,000 µSTX | 1,000,000 STX max |
| Milestone approvals needed | 2 | Reviewers needed to release a payout |

---

##  Roadmap

- [ ] sBTC support for BTC-native grants
- [ ] BNS identity integration for proposer profiles
- [ ] NFT-based voting power (reputation weighting)
- [ ] Frontend dApp (React + Stacks.js)
- [ ] On-chain comments & discussion per proposal