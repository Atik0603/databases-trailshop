# Week 48 — Exercises: Database Administration, Security, and NoSQL
 
> [!IMPORTANT]
> **_How to Complete These Exercises_**
> Write your answers directly in the highlighted **Your Answer** / **Your SQL** fields below each task. Replace the placeholder text with your own work before submitting. This week includes the **last required TrailShop project work**: Tasks 1–2, the theory review, and the final project submission at the end of this file. Other sections are marked recommended practice.
 
These exercises let you practice the core topics from this week: managing access with roles and privileges, backing up and restoring databases, defending against SQL injection, and exploring NoSQL concepts — including PostgreSQL's own JSONB support. Work through them in order; the TrailShop project task builds on everything else.
 
> **Reminder:** All SQL in these exercises targets PostgreSQL. Use `psql` or pgAdmin to run your commands.
 
---
 
## TrailShop Project Task
 
This task expands your TrailShop database with real-world administration and security work. You will create roles, test permissions, practice backup/restore, defend against injection, and prototype a new feature using both relational and document-style design.
 
**Tables you are working with:**
`products`, `customers`, `orders`, `order_items`, `categories`, `product_categories`, `payments`
 
---
 
### Task 1 — Create Roles and Grant Privileges
 
Create three roles that reflect common access patterns in a web application. Connect to your TrailShop database as a superuser and run the following:
 
**a) Analyst role — read-only access to everything**
 
```sql
CREATE ROLE ts_analyst LOGIN PASSWORD 'analyst_pass';
 
GRANT USAGE ON SCHEMA public TO ts_analyst;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO ts_analyst;
```
 
**b) Warehouse role — read everything, update stock on products**
 
```sql
CREATE ROLE ts_warehouse LOGIN PASSWORD 'warehouse_pass';
 
GRANT USAGE ON SCHEMA public TO ts_warehouse;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO ts_warehouse;
GRANT UPDATE (stock_quantity) ON products TO ts_warehouse;
```
 
**c) Application role — read/write access for the web app**
 
```sql
CREATE ROLE ts_app LOGIN PASSWORD 'app_pass';
 
GRANT USAGE ON SCHEMA public TO ts_app;
GRANT SELECT, INSERT, UPDATE ON products TO ts_app;
GRANT SELECT, INSERT, UPDATE ON orders TO ts_app;
GRANT SELECT, INSERT, UPDATE ON order_items TO ts_app;
GRANT SELECT, INSERT, UPDATE ON customers TO ts_app;
```
 
> Think about it: why does `ts_app` not get DELETE on any table? Why does `ts_warehouse` only get UPDATE on a single column?
 
> [!NOTE]
> **_Your Answer_**
>
> **Changes I made to the template SQL.** My stock column is called `stock`, not `stock_quantity`, so I granted `UPDATE (stock)`. My database also had no `payments` table, so before running any `GRANT ... ON ALL TABLES` I created a simple one. That statement only covers tables that already exist, so the order matters. Finally, `ts_app` also needs `USAGE` on the sequences behind the `SERIAL` id columns. Without it, an INSERT fails even though the role has the INSERT privilege on the table (see Task 2c).
>
> ```sql
> -- 0. payments table (my schema did not have one) - created BEFORE the grants
> CREATE TABLE payments (
>     payment_id SERIAL PRIMARY KEY,
>     order_id   INTEGER NOT NULL REFERENCES orders(order_id),
>     amount     NUMERIC(10,2) NOT NULL CHECK (amount > 0),
>     method     VARCHAR(30),
>     paid_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP
> );
> INSERT INTO payments (order_id, amount, method) VALUES (1, 99.99, 'card');
>
> -- a) Analyst
> CREATE ROLE ts_analyst LOGIN PASSWORD 'analyst_pass';
> GRANT USAGE ON SCHEMA public TO ts_analyst;
> GRANT SELECT ON ALL TABLES IN SCHEMA public TO ts_analyst;
>
> -- b) Warehouse (column-level UPDATE on stock only)
> CREATE ROLE ts_warehouse LOGIN PASSWORD 'warehouse_pass';
> GRANT USAGE ON SCHEMA public TO ts_warehouse;
> GRANT SELECT ON ALL TABLES IN SCHEMA public TO ts_warehouse;
> GRANT UPDATE (stock) ON products TO ts_warehouse;
>
> -- c) Application
> CREATE ROLE ts_app LOGIN PASSWORD 'app_pass';
> GRANT USAGE ON SCHEMA public TO ts_app;
> GRANT SELECT, INSERT, UPDATE ON products TO ts_app;
> GRANT SELECT, INSERT, UPDATE ON orders TO ts_app;
> GRANT SELECT, INSERT, UPDATE ON order_items TO ts_app;
> GRANT SELECT, INSERT, UPDATE ON customers TO ts_app;
> -- needed for INSERT into tables with SERIAL ids
> GRANT USAGE ON SEQUENCE customers_customer_id_seq, orders_order_id_seq,
>       order_items_order_item_id_seq, products_product_id_seq TO ts_app;
> ```
>
> I checked the result with `\du ts_*` (the three roles exist) and `\dp products` (the privileges and the column privilege on `stock`).
>
> **Why `ts_app` has no DELETE.** This follows the principle of least privilege. The web application is the part of the system most exposed to attackers, and a bug or a SQL injection in it would run with this role's permissions. A DELETE is destructive and cannot be undone without a backup, so without it the worst an attacker can do is limited to inserting or changing rows. In a shop I don't need physical deletes anyway: orders and customers should be kept for history, and I can mark rows with a status such as `cancelled` instead. If a real deletion is needed, an administrator can do it with a more privileged account.
>
> **Why `ts_warehouse` has UPDATE on one column only.** The warehouse staff have exactly one job in the database: correct the stock quantity after deliveries and picking. A column-level grant lets them do that and nothing else, so they cannot change a price, a product name or a category, either by mistake or on purpose. They can still read every table (SELECT), which they need to see orders that must be packed. Table-wide UPDATE would give them far more power than the job requires.
 
---
 
### Task 2 — Test Permissions
 
Connect to the database as each role and verify that permissions work as expected. Document your results.
 
**a) Connect as ts_analyst:**
 
```sql
-- This should succeed:
SELECT * FROM products LIMIT 5;
 
-- This should fail:
INSERT INTO products (name, price) VALUES ('Test', 9.99);
 
-- This should also fail:
UPDATE products SET stock_quantity = 0 WHERE product_id = 1;
```
 
**b) Connect as ts_warehouse:**
 
```sql
-- This should succeed:
SELECT * FROM orders LIMIT 5;
 
-- This should succeed (column-level grant):
UPDATE products SET stock_quantity = 50 WHERE product_id = 1;
 
-- This should fail (no UPDATE on price):
UPDATE products SET price = 0.01 WHERE product_id = 1;
 
-- This should fail:
DELETE FROM products WHERE product_id = 1;
```
 
**c) Connect as ts_app:**
 
```sql
-- This should succeed:
INSERT INTO customers (first_name, last_name, email)
VALUES ('Test', 'User', 'test@example.com');
 
-- This should succeed:
UPDATE products SET price = 29.99 WHERE product_id = 1;
 
-- This should fail (no access to payments):
SELECT * FROM payments;
 
-- This should fail:
DROP TABLE products;
```
 
**Document your results:** For each query, record whether it succeeded or failed and what error message you received. Does every result match your expectations?
 
> [!NOTE]
> **_Your Answer_**
>
> I connected as each role from PowerShell, for example `psql -U ts_analyst -d trailshop -h localhost`, and ran the statements one by one. Before the tests I wrote down the original price and stock of product 1 (`SELECT price, stock FROM products WHERE product_id = 1;`), because two of the tests change that row, and I restored the values afterwards as the superuser. In the statements below I used `stock` instead of `stock_quantity`, because that is the real column name in my database.
>
> | Role | Statement | Result | Message |
> | --- | --- | --- | --- |
> | `ts_analyst` | `SELECT * FROM products LIMIT 5;` | Succeeded | 5 rows returned |
> | `ts_analyst` | `INSERT INTO products (name, price) VALUES ('Test', 9.99);` | Failed | `ERROR:  permission denied for table products` |
> | `ts_analyst` | `UPDATE products SET stock = 0 WHERE product_id = 1;` | Failed | `ERROR:  permission denied for table products` |
> | `ts_warehouse` | `SELECT * FROM orders LIMIT 5;` | Succeeded | rows returned |
> | `ts_warehouse` | `UPDATE products SET stock = 50 WHERE product_id = 1;` | Succeeded | `UPDATE 1` |
> | `ts_warehouse` | `UPDATE products SET price = 0.01 WHERE product_id = 1;` | Failed | `ERROR:  permission denied for table products` |
> | `ts_warehouse` | `DELETE FROM products WHERE product_id = 1;` | Failed | `ERROR:  permission denied for table products` |
> | `ts_app` | `INSERT INTO customers (first_name, last_name, email) VALUES ('Test', 'User', 'test@example.com');` | **Failed at first** | `ERROR:  permission denied for sequence customers_customer_id_seq` |
> | `ts_app` | the same INSERT, after `GRANT USAGE ON SEQUENCE ...` | Succeeded | `INSERT 0 1` |
> | `ts_app` | `UPDATE products SET price = 29.99 WHERE product_id = 1;` | Succeeded | `UPDATE 1` |
> | `ts_app` | `SELECT * FROM payments;` | Failed | `ERROR:  permission denied for table payments` |
> | `ts_app` | `DROP TABLE products;` | Failed | `ERROR:  must be owner of table products` |
>
> **Do the results match my expectations?** Almost all of them. The one surprise was the first INSERT as `ts_app`: it has the INSERT privilege on `customers`, but `customer_id` is a `SERIAL` column whose default calls `nextval()` on a sequence, and a sequence is a separate object with its own privileges. I fixed it with `GRANT USAGE ON SEQUENCE ...` (shown in Task 1). It is a good example of why every role needs to be tested with the real statements. Two other details are worth noting. The analyst's INSERT is rejected by the privilege check before PostgreSQL even looks at the missing columns, so the error is about permissions, not about NOT NULL. And `DROP TABLE` fails for `ts_app` with "must be owner", because only the owner of a table (or a superuser) can drop it, and privileges such as INSERT or UPDATE never include that right. If I run the INSERT of the test customer a second time it fails with a duplicate-key error on the email, because the email column is unique.
 
---
 
### Task 3 — Backup with pg_dump (Optional)
 
> [!TIP]
> **Recommended practice.** Do Tasks 3–6. They are not required to finish the TrailShop project. They prepare you for the exams.
 
Create a backup of your TrailShop database in custom format. Run this in your operating system terminal (not inside psql):
 
```bash
pg_dump -U postgres -Fc trailshop > trailshop_backup.dump
```
 
Verify the backup file was created:
 
```bash
# Check file exists and has a reasonable size
ls -lh trailshop_backup.dump
```
 
You can also inspect the backup contents without restoring:
 
```bash
pg_restore --list trailshop_backup.dump
```
 
> The `-Fc` flag creates a custom-format archive. This format supports selective restore (individual tables) and is compressed automatically.
 
> [!NOTE]
> **_Your Answer_**
>
> I ran the backup in Windows PowerShell, not inside psql. I used the `-f` option to name the output file instead of the `>` redirect from the template, because in Windows PowerShell `>` re-encodes the output as text and can corrupt a binary custom-format archive.
>
> ```powershell
> pg_dump -U postgres -Fc -f trailshop_backup.dump trailshop
> dir trailshop_backup.dump
> pg_restore --list trailshop_backup.dump
> ```
>
> `dir` (the PowerShell equivalent of `ls -lh`) shows that the file exists and is not empty. `pg_restore --list` prints the table of contents of the archive: the tables, sequences, constraints, indexes and the `TABLE DATA` entries, one line each. That list is what makes a selective restore possible, and it also proves that the file is a valid archive without restoring anything.
 
---
 
### Task 4 — Selective Restore (Optional)
 
Practice restoring a single table from your backup.
 
**a) Drop the order_items table:**
 
```sql
DROP TABLE order_items;
```
 
**b) Restore only that table from the backup:**
 
```bash
pg_restore -U postgres -d trailshop -t order_items trailshop_backup.dump
```
 
**c) Verify the restore worked:**
 
```sql
SELECT COUNT(*) FROM order_items;
SELECT * FROM order_items LIMIT 5;
```
 
> If you get a foreign key error during restore, you may need to restore the table without constraints first, then add them back. This is a common real-world challenge.
 
> [!NOTE]
> **_Your Answer_**
>
> I dropped `order_items` with `DROP TABLE order_items;` (nothing references it, so no CASCADE was needed) and then ran `pg_restore -U postgres -d trailshop -t order_items trailshop_backup.dump`. The command printed no error, and `SELECT COUNT(*) FROM order_items;` returned the original number of rows, so the data was back.
>
> But `\d order_items` showed that the restore with `-t` was **incomplete**. It recreated the columns, the data and the CHECK constraints, but it did not restore the primary key, the two foreign keys, the `nextval(...)` default of `order_item_id`, or the sequence. The table looked fine in `SELECT`, yet new rows would not get an automatic id and nothing would enforce the relationships to `orders` and `products`. The reason is that in the archive the primary key, the foreign keys, the sequence and the default are separate entries, and `-t` restores only the table itself.
>
> I fixed it by restoring from a list file, which selects every archive entry that belongs to the table. First I dropped the half-restored table again:
>
> ```powershell
> pg_restore -l trailshop_backup.dump | Select-String 'order_items' | ForEach-Object { $_.Line } | Set-Content -Encoding ascii order_items.list
> pg_restore -U postgres -d trailshop -L order_items.list trailshop_backup.dump
> ```
>
> The first command writes the archive entries that mention `order_items` into `order_items.list`, and the second restores only those. This time `\d order_items` showed the primary key, both foreign keys (the one to `orders` with `ON DELETE CASCADE`), the sequence default and the CHECK constraints. The list also contains the `ACL` entry, so the privileges that were lost when the table was dropped (for example `SELECT` for `ts_analyst`) were restored too. Dropping a table removes its grants, and a plain `-t` restore does not bring them back. The foreign-key warning in the template did not appear for me, because `orders` and `products` still existed, so the constraints could be re-created immediately. If the parent tables were missing, I would restore them first.
 
---
 
### Task 5 — SQL Injection Exercise (Optional)
 
**a) Vulnerable code — do NOT use this pattern:**
 
```python
# VULNERABLE — string concatenation builds the SQL
def search_products(search_term):
    query = "SELECT * FROM products WHERE name LIKE '%" + search_term + "%'"
    cursor.execute(query)
    return cursor.fetchall()
 
# An attacker could pass:
# search_term = "'; DROP TABLE products; --"
# Resulting SQL:
# SELECT * FROM products WHERE name LIKE '%'; DROP TABLE products; --%'
```
 
**b) Safe version — parameterized query:**
 
```python
# SAFE — the database driver handles escaping
def search_products(search_term):
    query = "SELECT * FROM products WHERE name LIKE %s"
    cursor.execute(query, (f"%{search_term}%",))
    return cursor.fetchall()
```
 
**Explain the difference:** In the vulnerable version, user input is pasted directly into the SQL string, so the database cannot distinguish between code and data. In the parameterized version, the query structure is sent separately from the values — the database knows exactly which parts are SQL and which are data, making injection impossible.
 
> [!NOTE]
> **_Your Answer_**
>
> In the vulnerable version I build one string out of my own SQL and the user's text, so PostgreSQL receives a single piece of text and has to guess where my code ends and the user's data begins. An attacker who types `'; DROP TABLE products; --` closes my string with the quote, ends the statement with the semicolon, adds a second statement of their own, and the `--` turns the rest of my query into a comment, so the database simply runs it. In the safe version I send the query with a placeholder (`%s`) and the value separately. The query is parsed first, so its structure is fixed before any user data exists, and the value is then used only as a plain value for the `LIKE` comparison. The same text `'; DROP TABLE products; --` is then just a very strange product name to search for, and the search returns no rows. One detail I need to remember: the wildcard characters `%` go inside the parameter value (`f"%{search_term}%"`), never inside the query string next to a `%s`.
 
---
 
### Task 6 — Design a Reviews Feature (Relational vs. Document) (Optional)
 
Design a product reviews feature for TrailShop using both approaches.
 
**a) Relational design:**
 
```sql
CREATE TABLE reviews (
    review_id   SERIAL PRIMARY KEY,
    product_id  INTEGER NOT NULL REFERENCES products(product_id),
    customer_id INTEGER NOT NULL REFERENCES customers(customer_id),
    rating      SMALLINT NOT NULL CHECK (rating BETWEEN 1 AND 5),
    title       VARCHAR(200),
    body        TEXT,
    created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```
 
**b) JSON document design (as you might store it in MongoDB or a JSONB column):**
 
```json
{
  "product_id": 42,
  "product_name": "Trail Runner Pro",
  "reviews": [
    {
      "customer": { "id": 7, "name": "Anna M." },
      "rating": 5,
      "title": "Best trail shoes ever",
      "body": "Comfortable from day one, great grip on wet rocks.",
      "created_at": "2026-10-15T14:30:00Z"
    },
    {
      "customer": { "id": 12, "name": "Erik L." },
      "rating": 3,
      "title": "Good but runs narrow",
      "body": "Quality is fine but I needed a half size up.",
      "created_at": "2026-11-02T09:15:00Z"
    }
  ]
}
```
 
**c) Comparison — write your own version of these points:**
 
1. **Data integrity:** The relational design enforces foreign keys and check constraints at the database level; the document design relies on application code to validate.
2. **Read performance:** The document design returns a product and all its reviews in a single read with no joins; the relational design requires a JOIN.
3. **Write flexibility:** Adding a new field (e.g., `helpful_count`) is trivial in the document — just include it. In the relational model you need an `ALTER TABLE`.
4. **Querying across reviews:** "Find all reviews with rating >= 4" is a simple `WHERE` clause in the relational model but requires reaching into nested arrays in the document model.
 
> [!NOTE]
> **_Your Answer_**
>
> 1. **Data integrity.** In the relational table, PostgreSQL itself rejects a review for a product or customer that does not exist (the foreign keys) and a rating of 7 (the `CHECK`). In the document, nothing stops a review from containing `"rating": 7` or a customer id that was deleted long ago, so my application code must check everything, and any bug can leave bad data behind.
> 2. **Read performance.** To show a product page with all its reviews, the document design needs one lookup, because everything is stored together. The relational design joins `products`, `reviews` and `customers`. With indexes that join is fast too, but the document is simpler and quicker when the whole page is always read at once.
> 3. **Write flexibility.** If I want a new field such as `helpful_count`, I can start writing it into new review documents immediately, and old ones still work. In the table I need `ALTER TABLE reviews ADD COLUMN helpful_count INTEGER DEFAULT 0;`, which is a schema change, although it gives every row a consistent value.
> 4. **Querying across reviews.** "All reviews with rating of at least 4, across all products" is a plain `SELECT ... WHERE rating >= 4` on the table, and an index on `rating` makes it fast. In the document model the reviews are buried in an array inside each product, so the query has to look into every product document and unpack the arrays.
> 5. **Duplicated data (my addition).** The document stores the customer's name inside each review. If the customer changes their name, I must update it in every document that contains it, whereas in the relational design the name lives in one row of `customers`.
>
> My conclusion is that the reviews feature fits the relational model well, because reviews are queried on their own (averages, filters, moderation) and need integrity. A JSONB column would be a reasonable compromise if reviews had many optional fields.
 
---
 
## Theory Review
 
Answer each question in your own words. Refer back to the lecture material when needed.
 
1. **What is the difference between a role and a user in PostgreSQL?**
   _(Hint: In modern PostgreSQL, the distinction is simpler than you might expect.)_
 
> [!NOTE]
> **_Your Answer_**
>
> In modern PostgreSQL there is no real difference: both are **roles**. A "user" is simply a role that has the `LOGIN` attribute, so it can connect to the database. `CREATE USER name` is the same as `CREATE ROLE name WITH LOGIN`. A role without `LOGIN` cannot connect, so it works as a **group** that I put privileges on and then grant to individual user roles. This way I manage permissions in one place.
 
2. **What does `GRANT USAGE ON SCHEMA` do, and why is it needed before granting table-level privileges?**
 
> [!NOTE]
> **_Your Answer_**
>
> `GRANT USAGE ON SCHEMA public TO role` allows the role to look up and access the objects that live inside that schema. A schema is like a folder: the table privilege (for example `SELECT`) says what the role may do with the table, but to reach the table at all the role must first be allowed into the schema. Without `USAGE`, a role that has `SELECT` on `products` still gets `permission denied for schema public`. So I need both: `USAGE` on the schema, then the privileges on the tables.
 
3. **What are default privileges and when would you use them?**
   _(Hint: think about tables that will be created in the future.)_
 
> [!NOTE]
> **_Your Answer_**
>
> Default privileges are rules created with `ALTER DEFAULT PRIVILEGES` that tell PostgreSQL which privileges to grant automatically on objects created **in the future**. A normal `GRANT SELECT ON ALL TABLES IN SCHEMA public` affects only the tables that exist at that moment, so a table created next week would be invisible to the analyst role until someone remembers to grant access again. I use default privileges to avoid this, for example `ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO trailshop_readonly;`. One detail is that the rule applies to objects created by the role that ran the command (or by the role named in `FOR ROLE`).
 
4. **What is the difference between `pg_dump` and `pg_dumpall`?**
   _(Consider: what does each one back up?)_
 
> [!NOTE]
> **_Your Answer_**
>
> `pg_dump` backs up **one database** (its tables, data, indexes and so on) and can write several formats, including the compressed custom format used with `pg_restore`. It does not include server-wide objects such as roles and tablespaces. `pg_dumpall` backs up **the whole server**: every database plus the global objects like roles and their passwords, and it writes plain SQL only. A common strategy is `pg_dumpall --globals-only` for the roles plus a `pg_dump -Fc` for each database, because the roles must exist before a database with owners and grants can be restored.
 
5. **Explain how SQL injection works in 2–3 sentences.**
 
> [!NOTE]
> **_Your Answer_**
>
> SQL injection happens when an application builds a SQL statement by pasting user input into the query text. The attacker enters input that contains SQL syntax, such as a quote and `OR '1'='1'`, so the database cannot tell the developer's code from the attacker's data and runs the changed query. With this the attacker can bypass a login, read other tables (`UNION SELECT`) or even delete data.
 
6. **Why are parameterized queries the primary defense against SQL injection?**
   _(What fundamental problem do they solve?)_
 
> [!NOTE]
> **_Your Answer_**
>
> They solve the root cause, which is the mixing of code and data. With a parameterized query the SQL text with placeholders and the values are sent separately, so the structure of the query is fixed before the user's value arrives, and the value can only ever be treated as data, never parsed as SQL. Quotes, semicolons and `--` in the input then have no special meaning. Other defenses such as input validation, escaping and a web application firewall try to filter out dangerous input, and a clever attacker can often get around a filter, so I use them only as an extra layer.
 
7. **Name four types of NoSQL databases and give one use case for each.**
   _(Document, key-value, column-family, graph — what is each good at?)_
 
> [!NOTE]
> **_Your Answer_**
>
> - **Document database** (for example MongoDB): stores JSON-like documents, good for a product catalog where each product has different attributes (a tent has capacity and weight, a GPS has battery life).
> - **Key-value store** (for example Redis): maps a key to a value in memory, good for caching and for session data, for example caching a product page for an hour.
> - **Column-family store** (for example Cassandra): built for very high write volume spread across many servers, good for time-series data such as IoT sensor readings or event logs.
> - **Graph database** (for example Neo4j): stores nodes and relationships, good for recommendations such as "customers who bought this tent also bought this stove", and for fraud detection.
 
8. **What is the CAP theorem?**
   _(Briefly explain the three properties and the trade-off.)_
 
> [!NOTE]
> **_Your Answer_**
>
> The CAP theorem says that a distributed database can guarantee only two of these three properties at the same time: **Consistency** (every read returns the most recent write), **Availability** (every request gets an answer, even if it is not the newest data) and **Partition tolerance** (the system keeps working when the network between nodes fails). Network failures cannot be avoided in a distributed system, so partition tolerance is a must, and the real choice is between consistency and availability during a failure. A CP system refuses to answer rather than return stale data, and an AP system always answers but may return old data, which is later fixed by eventual consistency.
 
9. **What is JSONB and how does it differ from JSON in PostgreSQL?**
   _(Think about storage, indexing, and performance.)_
 
> [!NOTE]
> **_Your Answer_**
>
> Both types store JSON in PostgreSQL, but they store it differently. `JSON` keeps the exact input text, including whitespace, key order and duplicate keys, and parses it again every time it is queried. `JSONB` converts the document into a binary format when it is inserted. This makes the insert a little slower, but queries are much faster because the text does not have to be parsed again. JSONB does not keep whitespace or key order (in my own test the keys came back in a different order than I wrote them) and keeps only the last value of a duplicate key. The biggest advantage is that JSONB supports indexing: a GIN index makes operators such as `@>` (contains) and `?` (has key) fast. For this reason JSONB is the right choice in almost every case, and plain JSON is only useful when I must preserve the exact original text.
 
10. **When would you choose a document database over a relational database?**
    _(Give at least two concrete scenarios.)_
 
---
 
> [!NOTE]
> **_Your Answer_**
>
> I would choose a document database when the data does not fit a fixed table structure or is almost always read as a whole:
>
> 1. **A product catalog with very different attributes.** Tents, GPS devices and sleeping bags each have their own fields. In a document database each product holds only its own fields, while in a relational design I would need many nullable columns or a separate attribute table with many joins.
> 2. **A content or blog system and user profiles with flexible fields.** A post with its comments and tags is read as one unit, so storing it as one document is fast and simple.
> 3. **Rapid prototyping, or very high write volume across many servers.** The schema can change without migrations, and the database scales horizontally.
>
> I would not choose it when I need strong integrity and complex relationships, such as orders, payments and stock, where ACID transactions and foreign keys matter. The golden rule from this week is to start relational. PostgreSQL's JSONB column often gives me the flexibility of a document database without a second system.
 
## Security Exercise — Spot and Fix the Vulnerabilities (Optional)
 
> [!TIP]
> **Recommended practice.** Do this section. It is not required to finish the TrailShop project. It prepares you for the exams.
 
Below are three code snippets that contain SQL injection vulnerabilities. For each one: identify the vulnerability, show a malicious input that would exploit it, and rewrite the code safely.
 
---
 
### Vulnerability 1 — Product Search
 
```python
# VULNERABLE
def search_products(category, min_price):
    query = f"SELECT * FROM products WHERE category = '{category}' AND price >= {min_price}"
    cursor.execute(query)
    return cursor.fetchall()
```
 
**Malicious input:**
 
```
category = "Shoes' OR '1'='1' --"
```
 
This would produce:
 
```sql
SELECT * FROM products WHERE category = 'Shoes' OR '1'='1' --' AND price >= 10
```
 
The `--` comments out the rest, and `'1'='1'` is always true — the attacker sees every product.
 
> [!NOTE]
> **_Your Answer_**
>
> **Vulnerability:** both parameters are pasted into the SQL string with an f-string. `category` is inside quotes, so an attacker can close the quote and add their own SQL. `min_price` is not in quotes at all, so it is even easier to exploit, because the attacker needs no quote character.
>
> **More malicious inputs:**
>
> - `min_price = "0 OR 1=1"` gives `... AND price >= 0 OR 1=1`, which returns every product.
> - `category = "x' UNION SELECT customer_id, email, NULL, NULL, NULL, NULL, NULL, NULL FROM customers --"` can read other tables (the number of columns must match the products table).
>
> **Fix:** use placeholders for both values, as in the safe version below. Parameters also solve the `min_price` problem, because the value is sent as a number and not as SQL text. I would also check in the application that `min_price` really is a number before using it.
>
> **Safe version:**
 
```python
def search_products(category, min_price):
    query = "SELECT * FROM products WHERE category = %s AND price >= %s"
    cursor.execute(query, (category, min_price))
    return cursor.fetchall()
```
 
---
 
### Vulnerability 2 — User Login
 
```python
# VULNERABLE
def login(username, password):
    query = f"SELECT * FROM customers WHERE email = '{username}' AND password_hash = '{password}'"
    cursor.execute(query)
    user = cursor.fetchone()
    return user is not None
```
 
**Malicious input:**
 
```
username = "admin@trailshop.com' --"
password = "anything"
```
 
This produces:
 
```sql
SELECT * FROM customers WHERE email = 'admin@trailshop.com' --' AND password_hash = 'anything'
```
 
The password check is commented out entirely — the attacker logs in as any user.
 
> [!NOTE]
> **_Your Answer_**
>
> **Vulnerability:** the username and the password are concatenated into the query. The attacker closes the string after the email and uses `--` to comment out the password condition, so the query only checks that the email exists. A second input that works without knowing any email is `username = "' OR '1'='1' --"`, which makes the whole `WHERE` condition true and returns the first customer in the table.
>
> **Fix:** parameterized query with `%s` for both values, so the input `admin@trailshop.com' --` is searched as one long email address that does not exist. In addition, in a real application I would never compare the password in SQL. I would fetch the row by email only, then check the password with a slow hashing function (bcrypt or argon2) in the application. The login query should also run as a role with only the privileges it needs, such as `SELECT` on `customers`.
>
> **Safe version:**
 
```python
def login(username, password):
    query = "SELECT * FROM customers WHERE email = %s AND password_hash = %s"
    cursor.execute(query, (username, password))
    user = cursor.fetchone()
    return user is not None
```
 
> In a real application you would also hash the password in your application code before comparing — never store or compare plaintext passwords.
 
---
 
### Vulnerability 3 — Inserting User Data
 
```python
# VULNERABLE
def add_customer(first_name, last_name, email):
    query = f"""INSERT INTO customers (first_name, last_name, email)
                VALUES ('{first_name}', '{last_name}', '{email}')"""
    cursor.execute(query)
    connection.commit()
```
 
**Malicious input:**
 
```
email = "test@x.com'); DELETE FROM customers; --"
```
 
This produces:
 
```sql
INSERT INTO customers (first_name, last_name, email)
VALUES ('Anna', 'Smith', 'test@x.com'); DELETE FROM customers; --')
```
 
The attacker's input closes the INSERT and adds a DELETE that wipes the entire customers table.
 
> [!NOTE]
> **_Your Answer_**
>
> **Vulnerability:** all three values are concatenated into an INSERT statement. The attacker finishes the INSERT with `')`, uses `;` to start a second statement, and comments out the rest with `--`. Because the code calls `connection.commit()` right after, the injected DELETE becomes permanent. Every field is vulnerable, not only `email`; `first_name` and `last_name` can be abused in the same way. A second danger is that injected text can be stored and used unsafely later (second-order injection), which is another reason to use parameters in every query, even for data that comes from my own database.
>
> **Fix:** use `%s` placeholders and pass the three values as a tuple, so the whole input is stored as plain text in the `email` column. This connects to Task 1: even if some other query in the app were still vulnerable, the `ts_app` role has no `DELETE` privilege, so the injected `DELETE FROM customers` would fail with `permission denied for table customers`. Parameterized queries stop the attack and least privilege limits the damage if I make a mistake somewhere.
>
> **Safe version:**
 
```python
def add_customer(first_name, last_name, email):
    query = """INSERT INTO customers (first_name, last_name, email)
               VALUES (%s, %s, %s)"""
    cursor.execute(query, (first_name, last_name, email))
    connection.commit()
```
 
---
 
## NoSQL Design Exercise — Blog System (Optional)
 
> [!TIP]
> **Recommended practice.** Do this section. It is not required to finish the TrailShop project. It prepares you for the exams.
 
Design a blog system with **users**, **posts**, **comments**, and **tags** using both relational and document approaches.
 
### Relational Design
 
```sql
CREATE TABLE users (
    user_id    SERIAL PRIMARY KEY,
    username   VARCHAR(50) UNIQUE NOT NULL,
    email      VARCHAR(255) UNIQUE NOT NULL,
    bio        TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
 
CREATE TABLE tags (
    tag_id   SERIAL PRIMARY KEY,
    name     VARCHAR(50) UNIQUE NOT NULL
);
 
CREATE TABLE posts (
    post_id    SERIAL PRIMARY KEY,
    user_id    INTEGER NOT NULL REFERENCES users(user_id),
    title      VARCHAR(300) NOT NULL,
    body       TEXT NOT NULL,
    status     VARCHAR(20) DEFAULT 'draft' CHECK (status IN ('draft', 'published', 'archived')),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
 
CREATE TABLE post_tags (
    post_id INTEGER REFERENCES posts(post_id) ON DELETE CASCADE,
    tag_id  INTEGER REFERENCES tags(tag_id) ON DELETE CASCADE,
    PRIMARY KEY (post_id, tag_id)
);
 
CREATE TABLE comments (
    comment_id SERIAL PRIMARY KEY,
    post_id    INTEGER NOT NULL REFERENCES posts(post_id) ON DELETE CASCADE,
    user_id    INTEGER NOT NULL REFERENCES users(user_id),
    body       TEXT NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```
 
### Document Design
 
**User document:**
 
```json
{
  "_id": "user_1",
  "username": "mountain_hiker",
  "email": "hiker@example.com",
  "bio": "I hike and write about it.",
  "created_at": "2026-06-01T10:00:00Z"
}
```
 
**Post document (with embedded comments and tags):**
 
```json
{
  "_id": "post_42",
  "author": {
    "user_id": "user_1",
    "username": "mountain_hiker"
  },
  "title": "Best Trails in Lakeland Finland",
  "body": "If you love forests and lakes, these trails are for you...",
  "status": "published",
  "tags": ["hiking", "finland", "nature"],
  "comments": [
    {
      "user_id": "user_5",
      "username": "trail_runner",
      "body": "Great list! I would add the Repovesi loop.",
      "created_at": "2026-06-15T08:30:00Z"
    },
    {
      "user_id": "user_8",
      "username": "nordic_adventures",
      "body": "Visited three of these last summer. Highly recommend!",
      "created_at": "2026-06-16T14:20:00Z"
    }
  ],
  "created_at": "2026-06-14T12:00:00Z",
  "updated_at": "2026-06-14T12:00:00Z"
}
```
 
**Comment-heavy post document (alternative — comments in a separate collection):**
 
```json
{
  "_id": "comment_101",
  "post_id": "post_42",
  "user_id": "user_5",
  "username": "trail_runner",
  "body": "Great list! I would add the Repovesi loop.",
  "created_at": "2026-06-15T08:30:00Z"
}
```
 
### Comparison
 
Write your own analysis using these five points as a starting framework:
 
1. **Reading a full post with comments:** The document model returns everything in one query. The relational model needs joins across `posts`, `comments`, `users`, and `post_tags`. Document wins for this read pattern.
 
2. **Updating a username:** In the relational model you update one row in `users`. In the document model the username is duplicated in every post and comment — you must update all of them. Relational wins for data consistency.
 
3. **Querying across posts:** "Find all posts tagged 'hiking' with more than 5 comments" is straightforward in SQL with GROUP BY and HAVING. In the document model you need to query inside arrays, which is possible but less natural.
 
4. **Schema flexibility:** Adding a `likes_count` to posts requires ALTER TABLE in the relational model. In documents you just start including the field — old documents without it still work fine.
 
5. **Data integrity:** The relational model guarantees (via foreign keys) that every comment references a real post and a real user. Documents have no such built-in enforcement — an application bug could create orphaned or inconsistent data.
 
> [!NOTE]
> **_Your Answer_**
>
> 1. **Reading a post page.** A blog page always shows the post, its author, its tags and its comments together. The document model fits this read exactly, because one lookup returns the complete page. In the relational model I need a query that joins `posts`, `users`, `comments` (and `users` again for the commenters) and `post_tags` with `tags`, and I must assemble the rows back into one page. With indexes on the foreign keys that is still fast, but the document is simpler and cheaper for this one pattern.
> 2. **Changing a username.** In the relational design the name is stored once, so one `UPDATE users` is enough and every post and comment shows the new name. In the document design the name is copied into every post and every comment of that user, so the update must touch all of them, and if one update fails the data becomes inconsistent. The relational design is clearly better when copied data can change.
> 3. **Querying across posts.** "Posts tagged hiking with more than 5 comments" is a short SQL query with a join, `GROUP BY` and `HAVING COUNT(*) > 5`, and the planner can use indexes. In a document database I would have to filter on the tags array and the size of the comments array, which is possible but less natural, and the results are limited by how the documents were designed.
> 4. **Schema flexibility.** Adding `likes_count` needs `ALTER TABLE posts ADD COLUMN likes_count INTEGER DEFAULT 0;` in PostgreSQL, a change that applies to all rows. In documents I can just start writing the field, and old documents still work, which helps when the requirements change often.
> 5. **Data integrity.** Foreign keys guarantee that a comment always points to a real post and a real user, and `ON DELETE CASCADE` removes the comments when a post is deleted. With documents, a bug in the application can leave a comment that refers to a deleted user or post, because nothing checks it.
>
> **My conclusion:** for the main data (users, posts, comments) I prefer the relational model, because the relationships matter and users change their data. The document model is a better fit for a read-heavy, rarely changing view of a post. In practice I could combine them: keep the data in PostgreSQL, and store the flexible parts (such as post metadata or settings) in a JSONB column, or cache the rendered post as a document in Redis.
 
---
 
## JSONB Practice (Optional)
 
> [!TIP]
> **Recommended practice.** Do this section. It is not required to finish the TrailShop project. It prepares you for the exams.
 
For these exercises, first create a table to work with:
 
```sql
CREATE TABLE product_reviews (
    review_id   SERIAL PRIMARY KEY,
    product_id  INTEGER NOT NULL REFERENCES products(product_id),
    review_data JSONB NOT NULL,
    created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
 
INSERT INTO product_reviews (product_id, review_data) VALUES
(1, '{"rating": 5, "title": "Excellent!", "body": "Best purchase this year.", "author": {"name": "Anna", "verified": true}, "tags": ["quality", "value"]}'),
(1, '{"rating": 3, "title": "Decent", "body": "Good but overpriced.", "author": {"name": "Erik", "verified": false}, "tags": ["overpriced"]}'),
(2, '{"rating": 4, "title": "Very good", "body": "Comfortable and durable.", "author": {"name": "Maria", "verified": true}, "tags": ["comfort", "durable"]}'),
(2, '{"rating": 1, "title": "Broke after a week", "body": "Returned it immediately.", "author": {"name": "Juha", "verified": true}, "tags": ["defective"]}'),
(3, '{"rating": 5, "title": "Perfect gift", "body": "Bought this for a friend, they loved it.", "author": {"name": "Liisa", "verified": false}, "tags": ["gift", "quality"]}');
```
 
---
 
### Query 1 — Extract text with `->>` operator
 
Select the review title and author name from all reviews:
 
```sql
SELECT
    review_data->>'title'                AS review_title,
    review_data->'author'->>'name'       AS author_name,
    (review_data->>'rating')::INTEGER    AS rating
FROM product_reviews;
```
 
> The `->>` operator extracts a value as text. The `->` operator extracts it as a JSON object (useful for nested access).
 
> [!NOTE]
> **_Your Answer_**
>
> The query returned 5 rows, one per review: Excellent! / Anna / 5, Decent / Erik / 3, Very good / Maria / 4, Broke after a week / Juha / 1 and Perfect gift / Liisa / 5. `review_data->'author'` returns the nested object as JSONB, and the next `->>'name'` takes the name from it as text. The `::INTEGER` cast turns the rating from text into a number, so it can be sorted or averaged.
 
---
 
### Query 2 — Check for a key with `?` operator
 
Find all reviews that contain a `tags` key:
 
```sql
SELECT review_id, review_data->>'title' AS title
FROM product_reviews
WHERE review_data ? 'tags';
```
 
Now try the opposite — find reviews that do NOT have a `tags` key:
 
```sql
SELECT review_id, review_data->>'title' AS title
FROM product_reviews
WHERE NOT (review_data ? 'tags');
```
 
> [!NOTE]
> **_Your Answer_**
>
> The first query returned all 5 reviews (review_id 1 to 5), because every review I inserted has a `tags` array. The second query returned 0 rows, for the same reason. The `?` operator checks only whether the top-level key exists, not what it contains. To see the second query return a row, I would insert a review without `tags`.
 
---
 
### Query 3 — Containment with `@>` operator
 
Find all reviews by verified authors:
 
```sql
SELECT review_id, review_data->>'title' AS title
FROM product_reviews
WHERE review_data @> '{"author": {"verified": true}}';
```
 
Find all reviews with a rating of 5:
 
```sql
SELECT review_id, review_data->>'title' AS title
FROM product_reviews
WHERE review_data @> '{"rating": 5}';
```
 
> The `@>` operator checks if the left JSONB value contains the right JSONB value. It works with nested structures.
 
> [!NOTE]
> **_Your Answer_**
>
> Verified authors: 3 rows, review 1 (Excellent!), review 3 (Very good) and review 4 (Broke after a week). Rating 5: 2 rows, review 1 (Excellent!) and review 5 (Perfect gift). The `@>` operator matches when the review contains the whole pattern, including nested keys, and it ignores all the other fields. This is the operator that a GIN index can speed up.
 
---
 
### Query 4 — Update with `jsonb_set`
 
Add a `helpful_count` field to a specific review:
 
```sql
UPDATE product_reviews
SET review_data = jsonb_set(review_data, '{helpful_count}', '0')
WHERE review_id = 1;
```
 
Update the author name in a review:
 
```sql
UPDATE product_reviews
SET review_data = jsonb_set(review_data, '{author,name}', '"Anna M."')
WHERE review_id = 1;
```
 
Verify your changes:
 
```sql
SELECT review_data FROM product_reviews WHERE review_id = 1;
```
 
> The second argument to `jsonb_set` is a path (as a text array), and the third is the new value (as JSONB).
 
> [!NOTE]
> **_Your Answer_**
>
> Each UPDATE changed 1 row. The final `SELECT` showed the review with `"helpful_count": 0` added and the author name changed to `"Anna M."`, while all the other fields stayed the same. The path `'{author,name}'` goes into the nested object, and the new value must be valid JSON, so the string needs both quote types (`'"Anna M."'`) and the number can be written as `'0'`. The keys are shown in a different order than I wrote them, because JSONB does not keep the key order.
 
---
 
### Query 5 — GIN Index
 
Create a GIN index on the JSONB column:
 
```sql
CREATE INDEX idx_reviews_data ON product_reviews USING GIN (review_data);
```
 
This index accelerates queries that use `@>`, `?`, `?|`, and `?&` operators. For example:
 
```sql
-- This query benefits from the GIN index:
SELECT review_id, review_data->>'title' AS title
FROM product_reviews
WHERE review_data @> '{"rating": 5}';
```
 
You can verify the index is being used with EXPLAIN:
 
```sql
EXPLAIN SELECT review_id, review_data->>'title'
FROM product_reviews
WHERE review_data @> '{"rating": 5}';
```
 
> With a small table the planner may choose a sequential scan anyway. GIN indexes show their value on larger datasets — thousands of rows and up.
 
> [!NOTE]
> **_Your Answer_**
>
> With only 5 rows, `EXPLAIN` showed a `Seq Scan on product_reviews` with the filter `review_data @> '{"rating": 5}'`, so the planner ignored the index. That is correct behavior, because reading one small page is cheaper than going through an index. To check that the index can be used, I ran `SET enable_seqscan = off;` in my session and repeated the `EXPLAIN`. The plan then changed to a `Bitmap Heap Scan` with a `Bitmap Index Scan on idx_reviews_data` and `Index Cond: (review_data @> '{"rating": 5}'::jsonb)`. So the GIN index supports this query, and PostgreSQL would choose it automatically on a table with thousands of rows. I switched the setting back with `RESET enable_seqscan;`.
 
---
 
## Final TrailShop Project Submission
 
This is the **last required project work** for the course. After completing Tasks 1–2 and the theory review, submit your complete TrailShop project package as described below. Weeks 49–51 are reserved for optional exam review — no further project submissions are required.
 
### Submission Requirements
 
Your final TrailShop project submission must include:
 
1. **Complete SQL script** (`trailshop_final.sql`) that:
   - Creates all tables with appropriate data types and constraints
   - Establishes all relationships (foreign keys)
   - Inserts sample data (at least 5 rows per table)
   - Includes at least 2 views
   - Includes at least 3 indexes (with justification in comments)
   - Creates at least 2 roles with appropriate privileges
   - Contains at least 1 transaction demonstration
 
2. **ER diagram** (image or PDF) showing your final schema with:
   - All entities and their attributes
   - Primary keys marked
   - Relationships with cardinality notation
   - Foreign keys indicated
 
3. **Query collection** (`trailshop_queries.sql`) containing at least 10 queries that demonstrate:
   - Multi-table joins (at least 3 tables)
   - Aggregation with GROUP BY and HAVING
   - Subqueries (at least one correlated)
   - A CTE
   - CASE expressions
   - Set operations (at least one)
 
4. **Reflection document** (`reflection.md`) — 300–500 words answering:
   - What was the most challenging part of building this database?
   - If you were to redesign it, what would you change and why?
   - How does your final schema differ from your Week 38 version? What drove the changes?
   - What did you learn about database design that you didn't expect?
 
### Grading Criteria
 
| Criterion                                              | Weight |
| ------------------------------------------------------ | ------ |
| Schema design (appropriate tables, types, constraints) | 25%    |
| Relationships and referential integrity                | 20%    |
| Query variety and correctness                          | 25%    |
| Security, indexes, and transactions                    | 15%    |
| Reflection quality and depth                           | 15%    |
 
---
 
## Summary
 
After completing these exercises you should be able to:
 
- Create roles and grant fine-grained privileges in PostgreSQL
- Back up a database and restore individual tables
- Recognize SQL injection vulnerabilities and fix them with parameterized queries
- Design data using both relational tables and JSON documents
- Query and manipulate JSONB data in PostgreSQL
 
Good work — these are skills you will use in every database project going forward. Submit your final TrailShop project package when you have finished the required tasks.
 
---
 
## Submission Checklist
 
**Required**
 
- [x] Roles created and privileges tested (Tasks 1–2)
- [x] Theory review questions answered
- [ ] Final project package submitted (`trailshop_final.sql`, ER diagram, `trailshop_queries.sql`, `reflection.md`)
 
**Recommended practice**
 
- [x] Backup created and a single table restored (Tasks 3–4)
- [x] SQL injection explanation written (Task 5)
- [x] Reviews feature compared in relational and document form (Task 6)
- [x] Security exercise completed
- [x] NoSQL blog design completed
- [x] JSONB practice queries completed
 
