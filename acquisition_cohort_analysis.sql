/* @datacloud.settings
{
  "version": 1,
  "service": "BIG_QUERY",
  "connectionInfo": {
    "billingProjectId": "project-9dad9a84-c6fc-4769-ae1"
  },
  "dialect": "GOOGLE_SQL"
}
*/


/*
Acquisition cohort analysis - groups customers based on when they first purchased from the store
I will use the month and the year to make the cohorts
For each cohort, get the number of customers and then calculate the retention rate at month 1, 3 and 6
	* (customers from the cohort who purchased in month i / total customers in the cohort) * 100

*/

--  when each customer purchased
with customer_cohorts as (
    select customerID,
    DATE_TRUNC(MIN( DATE(InvoiceDate)), month) as CohortMonth -- first time each customer each customer purchased, i want the month, so if c1 purchased on 12th dec and c2 3rd dec, they all become 1st dec
from `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail_processed`
group by customerID),

customer_activity as (
    select distinct
    t.customerID,
    c.cohortMonth,
    DATE_DIFF(
        DATE_TRUNC(DATE(t.invoiceDate), month),
        c.CohortMonth,
        Month
    ) as CohortIndex -- get the difference between the current purchase month and the first purchase
    
    from `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail_processed` t
    join customer_cohorts c
    on t.CustomerID = c.CustomerID
),
cohort_size as (
    select 
        CohortMonth,
        count(distinct CustomerID) as TotalCustomers -- count the number of customers who were acuired in that month year
    from customer_cohorts
    group by CohortMonth
),
retention as (
    select
        CohortMonth,
        CohortIndex,
        count(distinct CustomerID) as ReturningCustomers -- get the returning customers from that cohort grouped by the first purchase and when they returned
    from customer_activity
    group by CohortMonth, CohortIndex
)
select
    r.CohortMonth,
    s.TotalCustomers,
    r.CohortIndex,
    r.ReturningCustomers,
    ROUND(
        100.0 * r.ReturningCustomers / s.TotalCustomers,
        2
    ) AS RetentionRate
from retention r
join cohort_size s
    on r.CohortMonth = s.CohortMonth
where r.CohortIndex in (0,1,3,6)
order by r.CohortMonth, r.CohortIndex;



-- Acquisition cohort retention heatmap
CREATE OR REPLACE TABLE
`project-9dad9a84-c6fc-4769-ae1.uci_retail.cohort_retention_heatmap` AS
WITH customer_cohorts AS (
    SELECT
        CustomerID,
        DATE_TRUNC(MIN(DATE(InvoiceDate)), MONTH) AS CohortMonth
    FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail_processed`
    GROUP BY CustomerID
),

customer_activity AS (
    SELECT DISTINCT
        t.CustomerID,
        c.CohortMonth,
        DATE_DIFF(
            DATE_TRUNC(DATE(t.InvoiceDate), MONTH),
            c.CohortMonth,
            MONTH
        ) AS CohortIndex
    FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail_processed` t
    JOIN customer_cohorts c
        ON t.CustomerID = c.CustomerID
),

cohort_size AS (
    SELECT
        CohortMonth,
        COUNT(DISTINCT CustomerID) AS TotalCustomers
    FROM customer_cohorts
    GROUP BY CohortMonth
),

retention AS (
    SELECT
        CohortMonth,
        CohortIndex,
        COUNT(DISTINCT CustomerID) AS ReturningCustomers
    FROM customer_activity
    GROUP BY CohortMonth, CohortIndex
),

retention_rates AS (
    SELECT
        r.CohortMonth,
        s.TotalCustomers,
        r.CohortIndex,
        ROUND(
            100.0 * r.ReturningCustomers / s.TotalCustomers,
            2
        ) AS RetentionRate
    FROM retention r
    JOIN cohort_size s
        ON r.CohortMonth = s.CohortMonth
    WHERE r.CohortIndex IN (0, 1, 3, 6)
)

SELECT *
FROM retention_rates
PIVOT (
    MAX(RetentionRate)
    FOR CohortIndex IN (
        0 AS Month_0,
        1 AS Month_1,
        3 AS Month_3,
        6 AS Month_6
    )
)
ORDER BY CohortMonth;



-- Cohort revenue analysis using existing retention table

CREATE OR REPLACE TABLE
`project-9dad9a84-c6fc-4769-ae1.uci_retail.cohort_revenue_analysis` AS

WITH customer_cohorts AS (
    SELECT
        CustomerID,
        DATE_TRUNC(MIN(DATE(InvoiceDate)), MONTH) AS CohortMonth
    FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail_processed`
    GROUP BY CustomerID
),

cohort_revenue AS (
    SELECT
        c.CohortMonth,
        DATE_DIFF(
            DATE_TRUNC(DATE(t.InvoiceDate), MONTH),
            c.CohortMonth,
            MONTH
        ) AS CohortIndex,
        SUM(t.Quantity * t.UnitPrice) AS MonthlyRevenue
    FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail_processed` t
    JOIN customer_cohorts c
        ON t.CustomerID = c.CustomerID
    GROUP BY c.CohortMonth, CohortIndex
)

SELECT
    h.CohortMonth,
    h.TotalCustomers,
    h.Month_0,
    h.Month_1,
    h.Month_3,
    h.Month_6,
    r.CohortIndex,
    ROUND(r.MonthlyRevenue, 2) AS MonthlyRevenue

FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.cohort_retention_heatmap` h
LEFT JOIN cohort_revenue r
    ON h.CohortMonth = r.CohortMonth

ORDER BY h.CohortMonth, r.CohortIndex;
