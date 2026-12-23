# 01 — Web3 & Blockchain Fundamentals

## 1. Blockchain vs. Web3
- **Blockchain:** A shared, append-only ledger maintained by many independent nodes. Transactions are grouped into blocks linked by cryptographic hashes, making silent tampering detectable across the network.
- **Web3:** Applications built on top of blockchains where core rules live in smart contracts and users prove ownership with cryptographic keys instead of relying on one central company's database.
- **Hybrid Reality:** Real dApps do NOT put everything on-chain. Frontends stay on standard web hosting, heavy/private files stay off-chain, and only small, trust-critical state and rules live on-chain.

## 2. Evolution of the Web
| Era | Model | Who Controls Data | Identity / Login |
| :--- | :--- | :--- | :--- |
| **Web1 (1990–2004)** | Read-Only | Static site owner | None |
| **Web2 (2004–now)** | Read-Write | Central platform servers | Email/password, JWT/sessions |
| **Web3 (2014–now)** | Read-Write-Own | Shared network of nodes | Wallet (public address + private key) |

## 3. Core Building Blocks
- **Node:** Computer verifying rules and syncing blockchain state.
- **Wallet:** Holds private keys and signs transactions (does not physically store coins inside the app).
- **Smart Contract:** Immutable, public program deployed at an on-chain address that executes deterministic rules.
- **Consensus:** Mechanism (e.g., Proof of Stake) by which independent nodes agree on transaction order and validity.
- **Gas:** Fee paid for on-chain computation and storage to prevent spam and reward validators.
- **RPC (Remote Procedure Call):** Endpoint a frontend calls to read state (free, no wallet) or broadcast signed transactions.
- **Off-Chain Indexer:** Listens to contract Events to make historical data fast to search for UIs.

## 4. When Blockchain Beats a Normal Database (And When It Doesn't)
- **Use a normal DB (PostgreSQL/etc.) when:** One trusted organization controls the data, fast/cheap edits are needed, or private/large files must be stored.
- **Use a blockchain when:** Multiple parties without full mutual trust share critical state, history must be tamper-evident, or verification must outlive any single admin or server.

## 5. Core Trade-Offs to Design Around
1. **Cost:** On-chain storage is expensive -> store hashes/proofs on-chain, files off-chain.
2. **Privacy:** Public chains are readable forever -> never put personal data (PII) directly on-chain.
3. **Speed & UX:** Transactions take seconds to finalize and require wallet signing -> design clear pending/error states and keep read-only flows wallet-free where possible.

## 6. Official References Studied
- Ethereum.org — What is Web3?: https://ethereum.org/web3/
- Ethereum.org — Web2 vs Web3: https://ethereum.org/developers/docs/web2-vs-web3/

---

## 7. Check Yourself (In My Own Words — Monday Q&A Prep)
1. **Explain Web3 to a non-technical friend in 2 sentences:**
   > _[Write your own answer here]_

2. **Why is putting a student's name and PDF directly on a public blockchain a bad design?**
   > _[Write your own answer here]_

3. **What happens step-by-step when a dApp READS vs. WRITES to the blockchain?**
   > _[Write your own answer here]_

4. **One real campus or local Ethiopian problem I'm considering after studying this:**
   > _[Jot 1–2 rough ideas here — final decision comes tomorrow]_
git add .gitignore README.md docs/01-web3-fundamentals.md
git commit -m "docs: add Web3 fundamentals study notes and Q&A reflections"
git push
