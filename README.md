# Olist E-Commerce: Late Delivery and Customer Review Analysis

## Overview

When an Olist order arrives after the date promised at checkout, the customer gives it 1 or 2 stars 62% of the time. When it arrives on time, that happens 9% of the time. Late orders are only 6.7% of the 95,824 orders in this dataset, yet they account for 3,982 of the 12,272 low reviews.

So where do the late orders come from? The analysis looks at four angles: time, place, sellers and products. Lateness piles up in three peak months (Nov 2017, Feb 2018 and Mar 2018) and in 10 slow states, mostly in the north-east. It is worst where the two meet: 29.3% of orders are late, against 3.5% in other states outside peak months. Sellers and products do not explain it. Only 11 of 614 sellers are late 20% of the time or more, and they cause 133 of 5,308 late orders. The project ends with three things to try: more carrier capacity before peak months, better carrier routes to the slow states, and delivery estimates that fit the route.

## How it is built

The queries are written in SQL (DuckDB) and live in the `sql/` folder:

- `01_clean.sql` loads the raw files, checks them, and builds one table with a row for each delivered order that has a review.
- `02_analysis.sql` holds the queries behind each chart.
- `03_export.sql` saves the results as CSV files in `export/`, which feed the Tableau Public dashboard.

## Data and dashboard

- Data: [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) on Kaggle. The raw files in `data/` are the original files from Olist and have not been changed. Licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/), which also applies to the files in `export/` derived from it. This project is for non-commercial portfolio use.
- Dashboard: [Tableau Public](https://public.tableau.com/app/profile/mragils/viz/OlistE-CommerceLateDeliveryandCustomerReviewAnalysis/Dashboard)

![Dashboard](dashboard/dashboard.png)
