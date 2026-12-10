# Reflection – TrailShop Final Project

**a) Most challenging part**

The most challenging part was making the database behave correctly when several things change at the same time. Placing an order means inserting an order, inserting its items and lowering the stock, and if one step fails the others must not stay behind. I had to learn `currval`, `SAVEPOINT` and `UPDATE … FROM` before I understood why this has to be one transaction. The permissions were also harder than I expected: my application role could insert into `customers` but still got "permission denied for sequence", because `SERIAL` columns need `USAGE` on their sequences.

**b) What I would redesign and why**

I would remove the redundancy between `products.category_id` and the `product_categories` junction table. Right now a product has one main category and also a list of categories, and nothing forces the two to agree. I would keep only the junction table, or mark one category as the main one inside it. I would also add a `CHECK` that `shipped_date` is filled only when the status is `shipped` or `delivered`, and I would store the delivery address with the order again, so an old order never changes when a customer moves.

**c) Differences from my Week 38 design and what drove them**

In Week 38 I designed the model on paper. `OrderItem` had a composite key (order_id, product_id), customers had a full address, and orders had a `shipping_address`. The final schema is different in several ways:

- `order_items` has its own key `order_item_id`, which is simpler to reference and to join.
- The address columns were dropped, and `orders.shipped_date` was added to track shipping.
- Names were shortened (`stock_quantity` became `stock`, `weight_kg` became `weight_grams` as an integer to avoid decimals).
- The `product_categories` table was added so one product can belong to many categories.
- A `payments` table was added to separate money from orders.
- Views, indexes and roles did not exist in Week 38. They came from the Week 40–48 topics.

What kept driving the changes was working with real data: queries, constraints and tests showed which columns I actually needed. I kept my main Week 38 idea, storing `unit_price` in the order items so that old orders keep the price that was paid.

**d) What was unexpected**

The biggest surprise was the index experiment. On my small TrailShop database the indexes made almost no difference, and the timings were mostly noise. Only on a generated table with 200,000 rows did the difference become clear, with some lookups becoming hundreds of times faster. The second surprise was that restoring a single table with `pg_restore -t` brought back the data but not the primary key, foreign keys or sequence. I needed a list file (`-L`) to restore everything. Both showed me that I have to test what I believe, not assume it.
