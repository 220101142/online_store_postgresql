-- 3. Тауарды қосу, өзгерту және өшіру
-- Уақытша тауарды қосып, бағасын өзгертіп, өшіреміз.
BEGIN;
INSERT INTO shop_products VALUES (9999,2,'Оқу дәптері',900) RETURNING *;
UPDATE shop_products SET list_price = 1000 WHERE product_id = 9999 RETURNING *;
DELETE FROM shop_products WHERE product_id = 9999 RETURNING *;
ROLLBACK;

-- 4. Негізгі талдау
-- 1. Клиенттер қай қалаларда тұрады? Қайталанған қала бір рет шығады.
SELECT DISTINCT city FROM shop_customers ORDER BY city;

-- 2. Әр төленген тапсырыстың сомасы. Ең үлкен чек бірінші тұрады.
CREATE OR REPLACE VIEW shop_paid_totals AS
SELECT o.order_id, o.customer_id, o.order_date,
       SUM(i.quantity * i.unit_price) AS total
FROM shop_orders o JOIN shop_order_items i ON i.order_id = o.order_id
WHERE o.status = 'paid'
GROUP BY o.order_id, o.customer_id, o.order_date;
SELECT * FROM shop_paid_totals ORDER BY total DESC, order_id;

-- 3. Айлық түсім және орташа чек. View ішінде бір жол бір тапсырысқа тең.
SELECT date_trunc('month', order_date)::date AS month_start,
       COUNT(*) AS order_count, SUM(total) AS revenue,
       ROUND(AVG(total),2) AS average_check
FROM shop_paid_totals GROUP BY 1 ORDER BY 1;

-- 4. Кемінде екі рет сатып алған клиенттер. HAVING топ құрылған соң тексереді.
SELECT c.customer_id, c.customer_name, COUNT(*) AS purchases
FROM shop_customers c JOIN shop_paid_totals t ON t.customer_id = c.customer_id
GROUP BY c.customer_id, c.customer_name HAVING COUNT(*) >= 2
ORDER BY purchases DESC, c.customer_id;

-- 5. Орташа чектен қымбат тапсырыстар. Ішкі сұраныс шекті есептейді.
SELECT order_id, total FROM shop_paid_totals
WHERE total > (SELECT AVG(total) FROM shop_paid_totals)
ORDER BY total DESC, order_id;

-- 6. Барлық клиенттер, оның ішінде төленген тапсырысы жоқтар.
SELECT c.customer_name, COUNT(t.order_id) AS purchases,
       CASE WHEN COUNT(t.order_id) = 0 THEN 'Сатып алмаған'
            WHEN COUNT(t.order_id) = 1 THEN 'Бір рет алған'
            ELSE 'Қайта келген' END AS segment
FROM shop_customers c LEFT JOIN shop_paid_totals t ON t.customer_id = c.customer_id
GROUP BY c.customer_id, c.customer_name ORDER BY c.customer_id;

-- 7. Екі айдағы клиенттер жиындары. Әр жолда бірегей клиент ID-і шығады.
CREATE OR REPLACE VIEW shop_october_buyers AS
SELECT DISTINCT customer_id FROM shop_paid_totals
WHERE order_date >= DATE '2026-10-01' AND order_date < DATE '2026-11-01';
CREATE OR REPLACE VIEW shop_november_buyers AS
SELECT DISTINCT customer_id FROM shop_paid_totals
WHERE order_date >= DATE '2026-11-01' AND order_date < DATE '2026-12-01';

SELECT customer_id FROM shop_october_buyers UNION SELECT customer_id FROM shop_november_buyers ORDER BY 1;
SELECT customer_id FROM shop_october_buyers INTERSECT SELECT customer_id FROM shop_november_buyers ORDER BY 1;
SELECT customer_id FROM shop_october_buyers EXCEPT SELECT customer_id FROM shop_november_buyers ORDER BY 1;

-- 8. Санат ішінде сатылған дана бойынша рейтинг. Сатылмаған тауар да көрінеді.
WITH sold AS (
    SELECT i.product_id, SUM(i.quantity) AS units
    FROM shop_order_items i JOIN shop_orders o ON o.order_id = i.order_id
    WHERE o.status = 'paid' GROUP BY i.product_id
), product_sales AS (
    SELECT p.product_id, p.product_name, c.category_name, COALESCE(s.units,0) AS units
    FROM shop_products p JOIN shop_categories c ON c.category_id = p.category_id
    LEFT JOIN sold s ON s.product_id = p.product_id
)
SELECT category_name, product_name, units,
       RANK() OVER (PARTITION BY category_name ORDER BY units DESC) AS sales_rank,
       ROW_NUMBER() OVER (PARTITION BY category_name ORDER BY units DESC, product_id) AS row_num
FROM product_sales ORDER BY category_name, row_num;

-- 5. Кеңейтілген талдау
-- 9. Сатылған ай бойынша қайтарымнан кейін қалған түсім.
-- Қайтарым тапсырыстағы тауар жолын толық қамтиды.
CREATE OR REPLACE VIEW shop_monthly_sales AS
SELECT date_trunc('month',o.order_date)::date AS month_start,
       SUM(i.quantity*i.unit_price) AS gross,
       SUM(CASE WHEN f.order_id IS NULL THEN 0 ELSE i.quantity*i.unit_price END) AS refunded
FROM shop_orders o JOIN shop_order_items i USING(order_id)
LEFT JOIN shop_refunds f USING(order_id,product_id)
WHERE o.status='paid' GROUP BY 1;
SELECT month_start, gross, refunded, gross-refunded AS net,
       gross-refunded-LAG(gross-refunded) OVER (ORDER BY month_start) AS net_change
FROM shop_monthly_sales ORDER BY month_start;
SELECT SUM(gross) AS gross, SUM(refunded) AS refunded, SUM(gross-refunded) AS net FROM shop_monthly_sales;

-- 10. Промокод қолданылған және қолданылмаған ақылы тапсырыстар.
SELECT COALESCE(p.code,'Кодсыз') AS campaign, COUNT(*) AS orders_paid,
       ROUND(AVG(t.total),2) AS average_check
FROM shop_paid_totals t LEFT JOIN shop_order_promotions op USING(order_id)
LEFT JOIN shop_promotions p USING(promo_id)
GROUP BY p.code ORDER BY average_check DESC;

-- 11. Жаңа клиенттің келесі айда қайта сатып алу үлесі.
WITH visits AS (
    SELECT DISTINCT customer_id, date_trunc('month',order_date)::date AS month FROM shop_paid_totals
), cohorts AS (
    SELECT customer_id, MIN(month) AS first_month FROM visits GROUP BY customer_id
)
SELECT c.first_month, COUNT(*) AS new_buyers, COUNT(v.customer_id) AS returned,
       ROUND(100.0*COUNT(v.customer_id)/COUNT(*),1) AS retention_pct
FROM cohorts c LEFT JOIN visits v ON v.customer_id=c.customer_id
    AND v.month=c.first_month+INTERVAL '1 month'
WHERE c.first_month < (SELECT MAX(month) FROM visits)
GROUP BY c.first_month ORDER BY c.first_month;


-- 12. Әр санат ішіндегі тауарлардың табыс рейтингі (RANK, DENSE_RANK, ROW_NUMBER) және санаттағы үлесі (%)
WITH product_rev AS (
SELECT
c.category_name,
p.product_name,
SUM(i.quantity * i.unit_price) AS revenue
FROM shop_order_items i
JOIN shop_orders o ON o.order_id = i.order_id
JOIN shop_products p ON p.product_id = i.product_id
JOIN shop_categories c ON c.category_id = p.category_id
WHERE o.status = 'paid'
GROUP BY c.category_name, p.product_name
)
SELECT
category_name,
product_name,
revenue,
ROUND(100.0 * revenue / SUM(revenue) OVER (PARTITION BY category_name), 1) AS category_share_pct,
ROW_NUMBER() OVER (PARTITION BY category_name ORDER BY revenue DESC) AS row_num,
RANK() OVER (PARTITION BY category_name ORDER BY revenue DESC) AS rnk,
DENSE_RANK() OVER (PARTITION BY category_name ORDER BY revenue DESC) AS dense_rnk
FROM product_rev;

-- 13. Ең көп қайтарылатын (проблемалы) тауарлар мен қайтарым себептерінің рейтингі
SELECT
p.product_name,
c.category_name,
COUNT() AS refund_count,
STRING_AGG(DISTINCT r.reason, ', ') AS refund_reasons
FROM shop_refunds r
JOIN shop_products p ON p.product_id = r.product_id
JOIN shop_categories c ON c.category_id = p.category_id
GROUP BY p.product_id, p.product_name, c.category_name
HAVING COUNT() >= 3
ORDER BY refund_count DESC;



-- 14. RIGHT JOIN: Барлық промокодтарды (тіпті ешбір тапсырыста қолданылмаған кодтарды да) тексеру
SELECT p.code, p.discount_pct, COUNT(op.order_id) AS times_used
FROM shop_order_promotions op
RIGHT JOIN shop_promotions p ON op.promo_id = p.promo_id
GROUP BY p.promo_id, p.code, p.discount_pct;

-- 15. FULL OUTER JOIN: Барлық тапсырыстар мен қайтарымдарды толық салыстыру
SELECT o.order_id, o.status, f.product_id, f.reason
FROM shop_orders o
FULL OUTER JOIN shop_refunds f ON o.order_id = f.order_id
WHERE o.order_id <= 30;

-- 16. SELF JOIN: Бір қалада тұратын әртүрлі клиенттер жұбын табу
SELECT c1.city, c1.customer_name AS customer_1, c2.customer_name AS customer_2
FROM shop_customers c1
JOIN shop_customers c2 ON c1.city = c2.city AND c1.customer_id < c2.customer_id
LIMIT 15;