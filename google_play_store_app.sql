--1. Calculate the average rating for each category. Show only categories with more than 100 apps and sort by rating in descending order.
SELECT 
  Category,
  ROUND(AVG(CAST(Rating AS FLOAT)), 2) AS avg_rating,
  COUNT(*) AS app_count
FROM googleplaystore
WHERE Rating != 'NaN'
GROUP BY Category
HAVING COUNT(*) > 100
ORDER BY avg_rating DESC;

--2. Show the number of apps, average rating, and average Sentiment Polarity for each Content Rating group.
SELECT 
  g."Content Rating",
  COUNT(DISTINCT g.App) AS app_count,
  ROUND(AVG(CAST(g.Rating AS FLOAT)), 2) AS avg_rating,
  ROUND(AVG(CAST(r.Sentiment_Polarity AS FLOAT)), 3) AS avg_polarity
FROM googleplaystore g
LEFT JOIN googleplaystore_user_reviews r ON g.App = r.App
WHERE g.Rating != 'NaN'
GROUP BY g."Content Rating"
ORDER BY app_count DESC;

--3. Compare free and paid apps by average rating, total number of apps, and average review count.
SELECT 
  Type,
  COUNT(*) AS total_apps,
  ROUND(AVG(CAST(Rating AS FLOAT)), 2) AS avg_rating,
  ROUND(AVG(CAST(REPLACE(Reviews, ',', '') AS BIGINT)), 0) AS avg_reviews
FROM googleplaystore
WHERE Rating != 'NaN'
  AND Type IN ('Free', 'Paid')
GROUP BY Type;

--4. Calculate the number and percentage of Positive, Negative, and Neutral reviews for each app. Show only apps with at least 20 reviews.
SELECT 
  App,
  COUNT(*) AS total_reviews,
  SUM(CASE WHEN Sentiment = 'Positive' THEN 1 ELSE 0 END) AS positive,
  SUM(CASE WHEN Sentiment = 'Negative' THEN 1 ELSE 0 END) AS negative,
  SUM(CASE WHEN Sentiment = 'Neutral'  THEN 1 ELSE 0 END) AS neutral,
  ROUND(100.0 * SUM(CASE WHEN Sentiment = 'Positive' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_positive
FROM googleplaystore_user_reviews
WHERE Sentiment IS NOT NULL
GROUP BY App
HAVING COUNT(*) >= 20
ORDER BY pct_positive DESC;

--5. Group paid apps by price ranges: $0–1, $1–5, $5–20, $20+. Show the number of apps and average rating for each group.
SELECT
  CASE
    WHEN CAST(REPLACE(Price,'$','') AS FLOAT) < 1   THEN '1. $0-1'
    WHEN CAST(REPLACE(Price,'$','') AS FLOAT) < 5   THEN '2. $1-5'
    WHEN CAST(REPLACE(Price,'$','') AS FLOAT) < 20  THEN '3. $5-20'
    ELSE '4. $20+'
  END AS price_range,
  COUNT(*)                                           AS app_count,
  ROUND(AVG(CAST(Rating AS FLOAT)), 2)               AS avg_rating
FROM googleplaystore
WHERE Type = 'Paid'
  AND Price NOT IN ('0','NaN')
  AND Rating != 'NaN'
GROUP BY price_range
ORDER BY price_range;

--6. Calculate the average review length (number of characters) for each app. Show the TOP 10 apps with the longest average reviews.
SELECT
  App,
  COUNT(*)                                     AS review_count,
  ROUND(AVG(LENGTH(Translated_Review)), 1)     AS avg_len,
  MAX(LENGTH(Translated_Review))               AS max_len
FROM googleplaystore_user_reviews
WHERE Translated_Review IS NOT NULL
  AND Translated_Review != 'nan'
GROUP BY App
HAVING COUNT(*) >= 5
ORDER BY avg_len DESC
LIMIT 10;

--7. Extract the month name from the "Last Updated" column and find which month has the highest number of app updates.
SELECT
  SUBSTR("Last Updated", 1, INSTR("Last Updated",' ') - 1) AS update_month,
  COUNT(*) AS app_count
FROM googleplaystore
WHERE "Last Updated" IS NOT NULL
  AND "Last Updated" != 'NaN'
GROUP BY update_month
ORDER BY app_count DESC;

--8. Rank apps within each category by review count and show the TOP 3 apps per category. Display category, app name, review count, and rank.
WITH ranked AS (
  SELECT
    Category,
    App,
    CAST(REPLACE(Reviews, ',', '') AS BIGINT) AS review_count,
    DENSE_RANK() OVER (
      PARTITION BY Category
      ORDER BY CAST(REPLACE(Reviews, ',', '') AS BIGINT) DESC
    ) AS rnk
  FROM googleplaystore
  WHERE Reviews NOT IN ('NaN','')
)
SELECT Category, App, review_count, rnk
FROM ranked
WHERE rnk <= 3
ORDER BY Category, rnk;

--9. Calculate the Pearson correlation coefficient between average Sentiment Polarity and average Rating for each category.
WITH base AS (
  SELECT
    g.Category,
    CAST(g.Rating AS FLOAT) AS rating,
    CAST(r.Sentiment_Polarity AS FLOAT) AS polarity
  FROM googleplaystore g
  JOIN googleplaystore_user_reviews r ON g.App = r.App
  WHERE g.Rating != 'NaN'
    AND r.Sentiment_Polarity IS NOT NULL
),
stats AS (
  SELECT
    Category,
    AVG(rating) AS mu_r,
    AVG(polarity) AS mu_p,
    COUNT(*) AS n
  FROM base
  GROUP BY Category
)
SELECT
  b.Category,
  stats.n,
  ROUND(
    SUM((b.rating - stats.mu_r) * (b.polarity - stats.mu_p)) /
    NULLIF(
      SQRT(SUM(POWER(b.rating - stats.mu_r, 2)) *
           SUM(POWER(b.polarity - stats.mu_p, 2)))
    , 0)
  , 3) AS pearson_r
FROM base b
JOIN stats ON b.Category = stats.Category
GROUP BY b.Category, stats.n
HAVING stats.n > 100
ORDER BY pearson_r DESC;

--10. Create 3 groups based on Sentiment_Subjectivity (low < 0.3, medium 0.3–0.6, high > 0.6). For each group, calculate average polarity, review count, and app count.
SELECT
  CASE
    WHEN CAST(Sentiment_Subjectivity AS FLOAT) < 0.3 THEN '1_low (< 0.3)'
    WHEN CAST(Sentiment_Subjectivity AS FLOAT) <= 0.6 THEN '2_medium (0.3-0.6)'
    ELSE '3_high (> 0.6)'
  END AS subjectivity_group,
  COUNT(*) AS review_count,
  COUNT(DISTINCT App) AS app_count,
  ROUND(AVG(CAST(Sentiment_Polarity AS FLOAT)), 3) AS avg_polarity,
  ROUND(AVG(CAST(Sentiment_Subjectivity AS FLOAT)), 3) AS avg_subjectivity
FROM googleplaystore_user_reviews
WHERE Sentiment_Subjectivity NOT IN ('nan','')
  AND Sentiment_Polarity NOT IN ('nan','')
GROUP BY subjectivity_group
ORDER BY subjectivity_group;

--11. Find the category with the highest number of updated apps for each month. Display month, category, and update count.
WITH monthly AS (
  SELECT
    SUBSTR("Last Updated", 1, INSTR("Last Updated",' ') - 1) AS mon,
    Category,
    COUNT(*) AS cnt
  FROM googleplaystore
  WHERE "Last Updated" NOT IN ('NaN','')
  GROUP BY mon, Category
),
ranked AS (
  SELECT *,
    DENSE_RANK() OVER (PARTITION BY mon ORDER BY cnt DESC) AS rnk
  FROM monthly
)
SELECT mon, Category, cnt
FROM ranked
WHERE rnk = 1
ORDER BY cnt DESC;

--12. Create buckets based on review count (<100, 100-1K, 1K-10K, 10K-100K, 100K+). Compare each bucket’s average rating with the overall average rating.
WITH buckets AS (
  SELECT
    App,
    CAST(Rating AS FLOAT) AS rating,
    CASE
      WHEN CAST(REPLACE(Reviews,',','') AS BIGINT) < 100     THEN '1.<100'
      WHEN CAST(REPLACE(Reviews,',','') AS BIGINT) < 1000    THEN '2.100-1K'
      WHEN CAST(REPLACE(Reviews,',','') AS BIGINT) < 10000   THEN '3.1K-10K'
      WHEN CAST(REPLACE(Reviews,',','') AS BIGINT) < 100000  THEN '4.10K-100K'
      ELSE '5.100K+'
    END AS bucket
  FROM googleplaystore
  WHERE Rating != 'NaN' AND Reviews NOT IN ('NaN','')
)
SELECT
  bucket,
  COUNT(*)                                     AS app_count,
  ROUND(AVG(rating), 2)                        AS avg_rating,
  ROUND(AVG(rating) - AVG(AVG(rating)) OVER(), 3) AS diff_from_global
FROM buckets
GROUP BY bucket
ORDER BY bucket;

--13. Calculate the difference between average ratings of free and paid apps within each category. Show only categories where the difference is greater than 0.3.
WITH pivot AS (
  SELECT
    Category,
    ROUND(AVG(CASE WHEN Type='Free' THEN CAST(Rating AS FLOAT) END), 2) AS free_avg,
    ROUND(AVG(CASE WHEN Type='Paid' THEN CAST(Rating AS FLOAT) END), 2) AS paid_avg,
    COUNT(CASE WHEN Type='Free' THEN 1 END) AS free_count,
    COUNT(CASE WHEN Type='Paid' THEN 1 END) AS paid_count
  FROM googleplaystore
  WHERE Rating != 'NaN' AND Type IN ('Free','Paid')
  GROUP BY Category
)
SELECT
  Category,
  free_avg,
  paid_avg,
  ROUND(paid_avg - free_avg, 2) AS paid_minus_free,
  free_count,
  paid_count
FROM pivot
WHERE free_avg IS NOT NULL
  AND paid_avg IS NOT NULL
  AND ABS(paid_avg - free_avg) > 0.3
  AND free_count > 10
  AND paid_count > 5
ORDER BY ABS(paid_avg - free_avg) DESC;

--14. Sort categories alphabetically and calculate a 5-category moving average using the previous 2 and next 2 categories' average ratings.
WITH cat_avg AS (
  SELECT
    Category,
    ROUND(AVG(CAST(Rating AS FLOAT)), 3) AS avg_rating,
    COUNT(*) AS app_count
  FROM googleplaystore
  WHERE Rating != 'NaN'
  GROUP BY Category
),
sliding AS (
  SELECT
    Category,
    avg_rating,
    app_count,
    ROUND(AVG(avg_rating) OVER (
      ORDER BY Category
      ROWS BETWEEN 2 PRECEDING AND 2 FOLLOWING
    ), 3) AS sliding_avg_5,
    ROUND(avg_rating - AVG(avg_rating) OVER (
      ORDER BY Category
      ROWS BETWEEN 2 PRECEDING AND 2 FOLLOWING
    ), 3) AS delta
  FROM cat_avg
)
SELECT * FROM sliding
ORDER BY Category;
