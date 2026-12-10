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

--Install the dataset from  https://archive.ics.uci.edu/dataset/352/online+retail.
-- It will download a spreadsheet which you can upload to your db. I used BigQuery.

-- View some othe data
SELECT * FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail` LIMIT 10; 

/*
| Column      | What to investigate                   |
| ----------- | ------------------------------------- |
| InvoiceNo   | Missing values, cancellations         |
| StockCode   | Missing or unusual product codes      |
| Description | Missing product descriptions          |
| Quantity    | Zero and negative quantities          |
| InvoiceDate | Missing or invalid dates              |
| UnitPrice   | Zero or negative prices               |
| CustomerID  | Missing customer identifiers          |
| Country     | Missing or inconsistent country names |
*/

-- Check for missing values

SELECT
 COUNT(*) AS total_rows,
 COUNTIF(InvoiceNo IS NULL) AS missing_invoice,
 COUNTIF(StockCode IS NULL) AS missing_stock_code,
COUNTIF(Description IS NULL) AS missing_description,
COUNTIF(Quantity IS NULL) AS missing_quantity,
COUNTIF(InvoiceDate IS NULL) AS missing_invoice_date,
COUNTIF(UnitPrice IS NULL) AS missing_unit_price,
COUNTIF(CustomerID IS NULL) AS missing_customer_id,
COUNTIF(Country IS NULL) AS missing_country
FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail`;

/*
Total rows: 541,909
Missing InvoiceNo: 0
Missing StockCode: 0
Missing Description: 1,454
Missing Quantity: 0
Missing InvoiceDate: 0
Missing UnitPrice: 0
Missing CustomerID: 135,080
Missing Country: 0
*/
--- Missingness is in descriptions which I don't care about at the moment so those rows can stays and customer ids. Those I have to drop.


-- check negative quantities
SELECT
	CASE
		WHEN Quantity =< 0 then 'negative/zero'
		
		else 'positive'
	end as quantity_category,
	count(*) as transaction_count
FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail`
group by quantity_category;


/*
[{

  "quantity_category": "positive",
  "transaction_count": "531285"

}, {
  "quantity_category": "negative/zero",
  "transaction_count": "10624"
}]
The negative and zero amounts could be cancellations
*/

-- check cancellations
SELECT
 CASE WHEN STARTS_WITH(LOWER(InvoiceNo), 'c')
 THEN 'Cancelled'
 ELSE 'Regular'
END AS invoice_type,
count(*) as transaction_count
from `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail`
group by invoice_type

/*
[{
  "invoice_type": "Regular",
  "transaction_count": "532621"

}, {
  "invoice_type": "Cancelled",
  "transaction_count": "9288"
}]
The numbers are quite close to the missing customer ids
*/

-- Check zero and negative prices
SELECT
    COUNTIF(UnitPrice < 0) AS negative_prices,
    COUNTIF(UnitPrice = 0) AS zero_prices,
    MIN(UnitPrice) AS minimum_price,
    MAX(UnitPrice) AS maximum_price,
    AVG(UnitPrice) AS average_price
FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail`;

/*
[{

  "negative_prices": "2",
  "zero_prices": "2515",
  "minimum_price": "-11062.06",
  "maximum_price": "38970.0",
  "average_price": "4.6111136260886454"

}]

negative prices and zero prices i will get rid of
the pricing seems to be skewed, there's a wide gap between the max and average
*/


-- Check for exact duplicate records

SELECT
    InvoiceNo,
    StockCode,
    Description,
    Quantity,
    InvoiceDate,
    UnitPrice,
    CustomerID,
    Country,
    COUNT(*) AS duplicate_count
FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail`
GROUP BY
    InvoiceNo,
    StockCode,
    Description,
    Quantity,
    InvoiceDate,
    UnitPrice,
    CustomerID,
    Country
HAVING COUNT(*) > 1
ORDER BY duplicate_count DESC;

/*
This identifies records that are identical across all
columns since they could inflate revenue and quantities

I will remove exact duplicate records and retaining
one copy of each record.
*/

-- Calculate the total number of excess duplicate rows

SELECT
    SUM(duplicate_count - 1) AS total_duplicate_rows
FROM (
    SELECT
        COUNT(*) AS duplicate_count
    FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail`
    GROUP BY
        InvoiceNo,
        StockCode,
        Description,
        Quantity,
        InvoiceDate,
        UnitPrice,
        CustomerID,
        Country
    HAVING COUNT(*) > 1
);

/*
Total excess duplicate rows is 5,286

*/


-- Check whether invoice dates can be converted to DATETIME

SELECT
    InvoiceDate,
    COUNT(*) AS occurrences
FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail`
WHERE InvoiceDate IS NOT NULL
    AND SAFE.PARSE_DATETIME('%m/%d/%y %H:%M', InvoiceDate) IS NULL
GROUP BY InvoiceDate
ORDER BY occurrences DESC;

/*
The expected date format is %m/%d/%y %H:%M.

For example: 6/5/11 11:37
*/


-- Check whether CustomerIDs are whole numbers
SELECT DISTINCT
    CustomerID
FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail`
WHERE CustomerID IS NOT NULL
    AND CustomerID != TRUNC(CustomerID);

/*
I want to check if I can safely convert the FLOAT values to integers and then to STRING and remove the unnecessary decimal places.
*/


-- Process the table

/*
Cleaning decisions:

1. Remove exact duplicate records using DISTINCT.
2. Remove records with missing CustomerIDs because
   customer-level analysis requires customer identifiers.
3. Remove records with missing invoice numbers.
4. Remove cancelled invoices.
5. Remove zero and negative quantities.
6. Convert InvoiceDate from STRING to DATETIME.
7. Convert CustomerID from FLOAT to STRING.

I am retaining missing product descriptions because they are not essential for the initial customer analysis.

*/

CREATE OR REPLACE TABLE
`project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail_processed` AS

SELECT DISTINCT
    InvoiceNo,
    StockCode,
    Description,
    Quantity,

    PARSE_DATETIME('%m/%d/%y %H:%M', InvoiceDate) AS InvoiceDate,

    UnitPrice,

    CAST(CAST(CustomerID AS INT64) AS STRING) AS CustomerID,

    Country

FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail`

WHERE CustomerID IS NOT NULL
    AND InvoiceNo IS NOT NULL
    AND InvoiceDate IS NOT NULL
    AND NOT STARTS_WITH(LOWER(InvoiceNo), 'c')
    AND Quantity > 0
    AND UnitPrice > 0
    AND REGEXP_CONTAINS(StockCode, r'^[0-9]{5}$') ;


-- Check the processed table

SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT InvoiceNo) AS unique_invoices,
    COUNT(DISTINCT CustomerID) AS unique_customers,
    COUNT(DISTINCT StockCode) AS unique_products
FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail_processed`;

/*
Record the results here after running the query:

Total rows: 358277
Unique invo: 18220
Unique customers: 4314
Unique products: 2785
*/


-- Check for missing values again

SELECT
 COUNT(*) AS total_rows,
 COUNTIF(InvoiceNo IS NULL) AS missing_invoice,
 COUNTIF(StockCode IS NULL) AS missing_stock_code,
COUNTIF(Description IS NULL) AS missing_description,
COUNTIF(Quantity IS NULL) AS missing_quantity,
COUNTIF(InvoiceDate IS NULL) AS missing_invoice_date,
COUNTIF(UnitPrice IS NULL) AS missing_unit_price,
COUNTIF(CustomerID IS NULL) AS missing_customer_id,
COUNTIF(Country IS NULL) AS missing_country
FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail_processed`;

-- No missing values


-- Check cancellations and non-positive quantities again

SELECT
    COUNTIF(STARTS_WITH(LOWER(InvoiceNo), 'c')) AS cancelled_invoices,
    COUNTIF(Quantity < 0) AS negative_quantities,
    COUNTIF(Quantity = 0) AS zero_quantities
FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail_processed`;

-- no negative or zero quantities


-- Check for remaining exact duplicates

SELECT
    COUNT(*) AS duplicate_groups
FROM (
    SELECT
        InvoiceNo,
        StockCode,
        Description,
        Quantity,
        InvoiceDate,
        UnitPrice,
        CustomerID,
        Country
    FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail_processed`
    GROUP BY ALL
    HAVING COUNT(*) > 1
);

/*
zero duplicates
*/

-- Check whether InvoiceDate is DATETIME

SELECT
    column_name,
    data_type
FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.INFORMATION_SCHEMA.COLUMNS`
WHERE table_name = 'online_retail_processed';
-- its datetime


-- Check zero and negative prices after cleaning
SELECT
    COUNTIF(UnitPrice < 0) AS negative_prices,
    COUNTIF(UnitPrice = 0) AS zero_prices,
    MIN(UnitPrice) AS minimum_price,
    MAX(UnitPrice) AS maximum_price,
    AVG(UnitPrice) AS average_price
FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail_processed`;

--- there are no negative prices, but we have 40 transactions with zero price

-- DELETE FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail_processed`
-- WHERE UnitPrice <= 0; cant on free tier

CREATE OR REPLACE TABLE
`project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail_processed` AS

SELECT *
FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail_processed`
WHERE UnitPrice > 0;

-- there are now no zero prices

-- stockcodes has some values that don't match what the dataset wants
-- from the dataset:
-- * StockCode: Product (item) code. Nominal, a 5-digit integral number uniquely assigned to each distinct product.


SELECT
    StockCode,
    Description,
    COUNT(*) AS transaction_count,
    SUM(Quantity * UnitPrice) AS total_revenue
FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail_processed`
WHERE NOT REGEXP_CONTAINS(StockCode, r'^[0-9]{5}$')
GROUP BY StockCode, Description
ORDER BY transaction_count DESC;

-- it lists stockcodes with alphanumerics, bank charges, post, etc


CREATE OR REPLACE TABLE
`project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail_processed` AS

SELECT *
FROM `project-9dad9a84-c6fc-4769-ae1.uci_retail.online_retail_processed`
WHERE REGEXP_CONTAINS(StockCode, r'^[0-9]{5}$');


