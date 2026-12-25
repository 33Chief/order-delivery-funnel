# Order-to-Delivery Funnel (PostgreSQL)

**Business question:** Where do online orders go wrong between purchase and delivery, and what should be fixed first?

I analyzed **99,092 real orders** from Olist, a Brazilian online marketplace, in SQL. The analysis follows each order from purchase to review, finds what makes deliveries late, and measures what lateness does to customer ratings.

> The data is real and anonymized. Olist published it for public use. I don't work for Olist, and the recommendations are my own.

**Short version:** [two-page PDF summary](Malcolm_Riley_Delivery_Work_Sample.pdf)

## Key findings

| Finding | Evidence |
|---|---|
| **Late deliveries wreck reviews** | Orders that arrive on time average 4.29 stars. Orders 4 to 7 days late average 2.10, and 58.6% of them get 1 star. |
| **Most late orders were shipped on time** | 72.3% of late deliveries left the seller by the deadline. The delay came after the carrier had the package. |
| **Sellers still matter** | Orders shipped after the deadline arrive late 21.1% of the time, against 5.4% for the rest. |
| **A few sellers cause most late shipments** | 100 sellers (3.4%) account for 54.3% of late shipments. |
| **Late deliveries come in spikes** | The late rate jumped to 12.4% in November 2017 and 19.0% in March 2018, against 4.5% the month after. |

## The funnel

| Step | Orders | Share of purchases |
|---|---:|---:|
| Purchased | 99,092 | 100.0% |
| Payment approved | 98,957 | 99.9% |
| Shipped | 97,377 | 98.3% |
| Delivered | 96,203 | 97.1% |
| **Delivered on time** | **89,672** | **90.5%** |
| On time, with 4 or 5 stars | 73,734 | 74.4% |

Before the review, the largest drop is on-time delivery: 6,531 orders arrived late.

## Recommendations

1. **Start with the carriers.** Track carrier time every week by state, and set an alert for spikes like March 2018. Rio de Janeiro is a good first target: it has a 12.1% late rate and about a quarter of all late orders.
2. **Work with the 100 sellers who ship late most.** If every seller shipped by the deadline, an estimated 1,309 late deliveries (20%) could be avoided.
3. **Message customers before a package is late.** Ratings fall sharply after day 3, so early notice is worth testing.
4. **Don't shorten delivery promises across the board.** They look generous, but cutting them by just 3 days would have raised the late rate from 7.0% to 13.1%.

## Selected SQL

**Estimating preventable late deliveries.** Each order that shipped late is compared with orders shipped on time to the same state in the same month, so seasonal spikes and distance don't distort the result.

```sql
WITH base AS (
    SELECT customer_state, DATE_TRUNC('month', purchased_at) AS month,
           AVG(is_late::int) AS expected_rate
    FROM order_facts
    WHERE is_delivered AND seller_missed_deadline = FALSE
    GROUP BY 1, 2
)
SELECT ROUND(SUM(f.is_late::int) - SUM(b.expected_rate)) AS preventable
FROM order_facts f
JOIN base b ON b.customer_state = f.customer_state
           AND b.month = DATE_TRUNC('month', f.purchased_at)
WHERE f.is_delivered AND f.seller_missed_deadline;
```

**Building the funnel in one pass.** `CROSS JOIN LATERAL` turns each order into six yes-or-no steps.

```sql
SELECT v.step_name, COUNT(*) FILTER (WHERE v.reached) AS orders
FROM order_facts f
CROSS JOIN LATERAL (VALUES
    (1, 'Purchased',         TRUE),
    (2, 'Payment approved',  f.approved_at IS NOT NULL),
    (3, 'Shipped',           f.shipped_at IS NOT NULL OR f.is_delivered),
    (4, 'Delivered',         f.is_delivered),
    (5, 'Delivered on time', f.is_delivered AND NOT f.is_late)
) AS v (step_no, step_name, reached)
GROUP BY v.step_no, v.step_name;
```

## Problems in the raw data

| Problem | Rows | What I did |
|---|---:|---|
| Shipped before payment was approved | 1,359 | Kept the order, left that step time empty |
| Orders with no items | 775 | Kept in the funnel, no seller or value |
| Orders with more than one review | 547 | Used the latest review |
| Orders outside the 20 full months | 349 | Left out |
| Delivered before it was shipped | 23 | Kept the order, left that step time empty |

## Repository guide

| File | Purpose |
|---|---|
| [docs/requirements.md](docs/requirements.md) | Stakeholders, metric definitions, and user stories |
| [sql/01_schema.sql](sql/01_schema.sql) | Tables, keys, constraints, and indexes |
| [sql/02_load_and_check.sql](sql/02_load_and_check.sql) | Loads the data and counts its problems |
| [sql/03_views.sql](sql/03_views.sql) | One row per order, with every date and delay |
| [sql/04_analysis.sql](sql/04_analysis.sql) | Ten business questions |
| [tests/checks.sql](tests/checks.sql) | Seven data and logic checks |
| [results/analysis_output.txt](results/analysis_output.txt) | Full output |

**SQL used:** multi-table joins, `LATERAL`, window functions (`LAG`, `RANK`, `FIRST_VALUE`, running totals), CTEs, `FILTER`, percentiles, `DISTINCT ON`, a z-test, materialized views, and constraints.

## Run it

Requires PostgreSQL 13 or later and Git. The data isn't copied into this repository. The first command below downloads it from Olist's own repository (about 120 MB).

```bash
git clone --depth 1 https://github.com/olist/work-at-olist-data data/olist
createdb order_delivery
psql -d order_delivery -f run_all.sql
```

It ends with `ALL CHECKS PASSED`.

## Assumptions and limits

- "Late" means delivered after the date promised to the customer. Arriving any time on that date counts as on time.
- The data shows when the carrier received and delivered a package, but not what happened in between or which carrier it was.
- The link between lateness and low ratings is strong but isn't proof of cause. Some late orders may have had other problems too.
- Customers whose first order was late came back slightly less often (1.35% against 1.87% within 180 days). That gap is just short of statistically significant, so I don't rely on it.

## Data source

[Olist public dataset](https://github.com/olist/work-at-olist-data), shared by Olist under the MIT License.
