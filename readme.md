Cohort analysis is a type of behavioral analytics that breaks down data by time periods (or cohorts) to identify patterns, trends, and behavioral changes over time within that period.

I wanted to practice writing CTEs so used SQL instead of imo the easier way to do analysis, Python, esp since the data comes in .csv

Anyway, I used BigQuery and Google sheets for the analysis.

There are different types of cohort analysis such as:
* Acquisition cohort - groups by when customers joined
* Behavioural cohort - groups by the actions the user performed
* Time-based cohort - a shared time period

I did an acquisition cohort analysis which simply means I grouped customers by the month they made their first purchase, then for each group calculared the retention rate at month 1, 3, and 6.

This is the![customer retention table](images/cohort_retention_heatmap.png)

Each row is a cohort. For example, the Dec 2010 row covers the 876 customers who first bought somthing at the store in December 2010.
Month 0 is the starting point. That's why the retention rate is 100% becayse everyone bought that month.

Month 1 is the percentage of customers who came back after a month.
Month 3 and 6 are those that are still buying but 3 to 6 months later.


From the heatmap, most new customers don't return. You can see how orangey the map is. Only about 15-25% return so the store loses 75-85% of customers. Dec 2010 is the exception. The retention rate is above 35% across all months.

