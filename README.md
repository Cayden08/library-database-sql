# Library Database Design and SQL

Relational database for a fictional library, **Green Grass Library**, built in MySQL: from database design (EERD) to table creation, data loading, analytical queries and a safe book-loan process that handles two staff issuing the same book at the same time.

![EERD](eerd.png)

## Database design

6 tables, loaded with the provided data:

| Table | Rows | Purpose |
|---|---|---|
| `MembershipTier` | 3 | Tiers and their borrowing limits |
| `Member` | 10 | Library members and their tier |
| `Staff` | 10 | Staff who process loans |
| `Book` | 20 | Book titles and the minimum tier needed to borrow them |
| `BookCopy` | 70 | Individual physical copies and their status |
| `LoanRecord` | 1,000 | Every loan: which copy, who borrowed it, who issued it, and when |

**Key design decisions**
- **`BookCopy` is separate from `Book`**, because each physical copy has its own status and loan history.
- **`MembershipTier` is its own table**, because borrowing limits are policy and may change. Both `Member` and `Book` reference it.
- **`LoanRecord` uses a composite primary key** (`BookID`, `CopyNo`, `BorrowedDateTime`) instead of a surrogate ID, since one copy can't be borrowed twice at the same moment.
- **Nullable where it makes sense:** `Occupation` (optional) and `ReturnedDateTime` (empty while a book is still on loan).

## Queries

| Query | What it answers | SQL techniques |
|---|---|---|
| Q1 | How many members borrowed the same title more than once? | Multi-table join, `GROUP BY ... HAVING`, subquery |
| Q2 | Does a member meet eligibility rules (age, late returns in the past 3 years, lost books)? | Correlated subqueries, `TIMESTAMPDIFF`, `DATE_SUB`, `IF` |
| Q3 | Can a member borrow a book (borrowing limit, tier, availability)? | Joins, `CASE` to rank tiers, `COUNT` |
| Q4 | How do we stop two staff issuing the same last copy? | Conditional `UPDATE ... LIMIT 1`, `ROW_COUNT()` check |

## Handling concurrent loans

**Problem:** two staff check availability at the same time, both see one copy left, and both issue it to different members.

**Fix:** instead of "check, then update", the copy is claimed in a **single conditional `UPDATE`** that only changes a row still marked `Available`, limited to one copy. Only one request can succeed. The process then checks `ROW_COUNT()`: if no row was claimed, the loan stops instead of creating a duplicate. The claimed copy number is looked up before inserting the loan record, so the record always matches the copy that was actually issued.

**Trade-offs considered**
- Without a transaction, a failure between the `UPDATE` and `INSERT` could leave a copy marked on loan with no loan record. Wrapping both steps in `START TRANSACTION` / `COMMIT` would fully prevent this.
- `ORDER BY CopyNo` makes copy selection predictable instead of arbitrary.

## Validation
- Compared `COUNT(*)` on every table with the expected row counts from the source data
- Spot-checked values with `SELECT *`
- Reverse-engineered the database in MySQL Workbench to confirm all tables, data types and relationships

## Files
| File | Contents |
|---|---|
| `schema.sql` | `CREATE TABLE` statements with primary and foreign keys |
| `queries.sql` | Q1–Q4 queries, including the improved loan process |
| `eerd.png` | Entity relationship diagram |

## Tools
MySQL, MySQL Workbench
