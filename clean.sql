-- Run from the folder holding orders.csv. All timestamps end up in IST.
CREATE OR REPLACE TABLE raw AS SELECT * FROM read_csv('orders.csv', header=true, all_varchar=true);

CREATE OR REPLACE TABLE typed AS
SELECT
  regexp_replace(trim(order_id), '-R$', '') AS order_id,
  customer_id, store_id, rider_id,
  CASE lower(trim(city))
    WHEN 'bengaluru' THEN 'Bengaluru' WHEN 'bangalore' THEN 'Bengaluru' WHEN 'blr' THEN 'Bengaluru'
    WHEN 'mumbai' THEN 'Mumbai' WHEN 'bombay' THEN 'Mumbai'
    WHEN 'gurugram' THEN 'Gurugram' WHEN 'gurgaon' THEN 'Gurugram'
    WHEN 'hyderabad' THEN 'Hyderabad' WHEN 'hyd' THEN 'Hyderabad'
    ELSE 'UNMAPPED: ' || city END AS city,
  -- UTC rows end in Z; IST = UTC + 5:30
  CASE WHEN created_at LIKE '%Z'
       THEN strptime(created_at, '%Y-%m-%dT%H:%M:%SZ') + INTERVAL '330 minutes'
       ELSE strptime(created_at, '%Y-%m-%d %H:%M:%S') END AS created_ist,
  source_system, upper(trim(status)) AS status,
  gmv::DOUBLE AS gmv, discount::DOUBLE AS discount, delivery_fee::DOUBLE AS delivery_fee,
  nullif(promo_code, '') AS promo_code,
  promised_minutes::DOUBLE AS promised_minutes, delivered_minutes::DOUBLE AS delivered_minutes,
  lower(is_test) = 'true' AS is_test
FROM raw;

-- One row per order per status; a refund row is not a duplicate of its order.
CREATE OR REPLACE TABLE dedup AS
SELECT * FROM typed
QUALIFY row_number() OVER (PARTITION BY order_id, status ORDER BY created_ist, source_system) = 1;

CREATE OR REPLACE TABLE refunds AS
SELECT order_id, -sum(gmv) AS refund_amount FROM dedup WHERE status = 'REFUNDED' GROUP BY order_id;

CREATE OR REPLACE TABLE orders_clean AS
SELECT d.*, coalesce(r.refund_amount, 0) AS refund_amount,
       hour(created_ist) < 4 AS is_night,
       created_ist >= TIMESTAMP '2026-09-28' AS since_launch
FROM dedup d LEFT JOIN refunds r USING (order_id)
WHERE d.status = 'DELIVERED' AND NOT d.is_test;