/*
DOWNWORK | SQL discussion guide

Open a new SSMS window. Run the USE line first. Then highlight one numbered
example and press F5. GO separates examples. A line starting with -- is a note.

Short presentation route: 01, 04, 06, 08, 09, 10, 11 and 30.
The numbers in brackets point to batches in 03_Backend_Queries.sql.
These examples unpack the main ideas. They omit application permission checks,
extra columns and related writes. Keep the original file for the complete SQL.
Examples 01-29 only read data. Example 30 changes a temporary practice table.
Expected results refer to the original sample data and can change over time.

How to read a query aloud:
  FROM       Which table do I start with?
  JOIN ... ON Which related rows belong together?
  WHERE      Which individual rows do I keep?
  GROUP BY   Which rows should I count or average together?
  HAVING     Which groups do I keep?
  SELECT     Which columns or calculations do I show?
  ORDER BY   In what order? TOP limits how many results appear.
*/
USE [FreelanceMarketplace];
GO

-- PART A. Build the Jobs screen one piece at a time

-- 01. What does job 121 pay? [012]
-- job_id is the primary key. It identifies one job even if titles repeat.
-- Expected: one open job with a budget of 950.00.
SELECT job_id, title, budget, job_status
FROM Job
WHERE job_id = 121;
GO

-- 02. Which five open jobs were posted most recently? [012]
-- DESC puts later dates first. The ID breaks ties between identical dates.
SELECT TOP (5) job_id, title, posted_at
FROM Job
WHERE job_status = 'Open'
ORDER BY posted_at DESC, job_id DESC;
GO

-- 03. How can I change a search without rewriting the query? [012]
-- DECLARE names a value. Try changing 900 to 1000. % means any text.
-- This practices the website's filters in SQL. React normally filters the list.
DECLARE @minimumBudget decimal(12,2) = 900;

SELECT job_id, title, budget
FROM Job
WHERE job_status = 'Open'
  AND budget >= @minimumBudget
  AND title LIKE '%storefront%'
ORDER BY budget DESC;
GO

-- 04. Which category does this job belong to? [012]
-- Job stores a category ID. Category stores its name.
-- j and c are short names (aliases). j.title means the title from Job.
SELECT j.title, c.name AS category
FROM Job AS j
JOIN Category AS c ON c.category_id = j.category_id
WHERE j.job_id = 121;
GO

-- 05. Who posted it? [012, 199]
-- Follow two foreign keys. Job points to a client profile, which points
-- to a user. Never assume client_id and user_id have the same value.
-- Expected: Nour Mansour. Brackets tell SQL Server that User is a table.
SELECT j.title, u.display_name AS client
FROM Job AS j
JOIN ClientProfile AS c ON c.client_id = j.client_id
JOIN [User] AS u ON u.user_id = c.user_id
WHERE j.job_id = 121;
GO

-- 06. Which skills does it require? [012, 017]
-- A job can require many skills. One skill can appear on many jobs.
-- JobSkill connects them by storing one job/skill pair per row.
-- Expected: React and TypeScript.
SELECT js.job_id, s.name AS required_skill
FROM JobSkill AS js
JOIN Skill AS s ON s.skill_id = js.skill_id
WHERE js.job_id = 121;
GO

-- 07. Who applied and how much did each person ask for? [037]
-- Start with Proposal because we want one result per application.
-- Expected: three rows. Dina Khalil submitted the lowest bid of 850.00.
SELECT u.display_name, p.bid_amount, p.delivery_days
FROM Proposal AS p
JOIN FreelancerProfile AS f ON f.freelancer_id = p.freelancer_id
JOIN [User] AS u ON u.user_id = f.user_id
WHERE p.job_id = 121
ORDER BY p.bid_amount;
GO

-- 08. Can we summarize those three rows in one line? [012, 037]
-- COUNT(*) counts rows. MIN finds the smallest amount. AVG finds the mean.
-- Expected: 3 bids, lowest 850, average 875.
SELECT COUNT(*) AS bids, MIN(bid_amount) AS cheapest, AVG(bid_amount) AS average_bid
FROM Proposal
WHERE job_id = 121;
GO

-- 09. Why might a query incorrectly say SIX proposals? [012]
-- Each of the three proposals is paired with BOTH skills.
-- Look at the repeated proposal IDs. These six rows are pairs, not six bids.
SELECT p.proposal_id, js.skill_id
FROM Proposal AS p
JOIN JobSkill AS js ON js.job_id = p.job_id
WHERE p.job_id = 121
ORDER BY p.proposal_id, js.skill_id;
GO

-- 10. How does the backend keep one row per job? [012]
-- Read the inner SELECT first. It counts only proposals for the current job.
-- It refers to j.job_id from outside, so it is a correlated subquery.
-- This is example 08 inside example 01. Remove the WHERE at the very end
-- to see the counts for all jobs. Jobs without bids get a count of zero.
SELECT j.job_id, j.title, j.budget,
       (SELECT COUNT(*)
        FROM Proposal AS p
        WHERE p.job_id = j.job_id) AS bids
FROM Job AS j
WHERE j.job_id = 121;
GO

-- 11. How do the two skill names fit into one cell? [012]
-- STRING_AGG combines text from multiple rows with a separator.
-- The real job card combines this idea with 04, 05 and 10.
SELECT STRING_AGG(s.name, ', ') AS skills
FROM JobSkill AS js
JOIN Skill AS s ON s.skill_id = js.skill_id
WHERE js.job_id = 121;
GO

-- PART B. Accounts and dashboards

-- 12. Which role does Dina have? [001]
-- UserRole connects accounts to roles. This retrieves the role only.
-- Python verifies passwords separately. A name or role cannot prove identity.
SELECT u.display_name, r.name AS account_role
FROM [User] AS u
JOIN UserRole AS ur ON ur.user_id = u.user_id
JOIN Role AS r ON r.role_id = ur.role_id
WHERE u.user_id = 41;
GO

-- 13. Why use LEFT JOIN on the account screen? [001]
-- Keep all three accounts even when they have no freelancer profile.
-- Only Dina has a headline. An inner JOIN would drop the other two rows.
SELECT u.display_name, f.headline
FROM [User] AS u
LEFT JOIN FreelancerProfile AS f ON f.user_id = u.user_id
WHERE u.user_id IN (1, 41, 161);
GO

-- 14. What has this freelancer made? [047, 048]
-- The pair (freelancer_id, item_no) identifies a portfolio entry.
-- Two different freelancers can both have an item numbered 1.
SELECT item_no, title, completed_on
FROM PortfolioItem
WHERE freelancer_id = 41
ORDER BY completed_on DESC;
GO

-- 15. Which jobs did the freelancer bookmark? [013]
-- EXISTS asks whether a matching saved pair is present.
-- Saving a job creates a link. It does not copy the job.
SELECT j.job_id, j.title
FROM Job AS j
WHERE EXISTS (
    SELECT 1 FROM SavedJob AS s
    WHERE s.job_id = j.job_id AND s.freelancer_id = 41
);
GO

-- 16. How many jobs are open? [005]
-- Without GROUP BY, COUNT returns one total. Expected: 180.
SELECT COUNT(*) AS open_jobs
FROM Job
WHERE job_status = 'Open';
GO

-- 17. Which categories have at least five open jobs? [005, 012]
-- WHERE removes closed jobs before counting. HAVING filters after counting.
-- Change 5 to 10 and predict what happens before running it.
SELECT c.name, COUNT(*) AS open_jobs
FROM Job AS j
JOIN Category AS c ON c.category_id = j.category_id
WHERE j.job_status = 'Open'
GROUP BY c.name
HAVING COUNT(*) >= 5
ORDER BY open_jobs DESC;
GO

-- PART C. Two ways to hire someone

-- 18. What packages can a visitor buy for service 1? [076, 084]
-- Custom quotes belong to a specific request. NULL means there is no request.
SELECT title, price, delivery_days
FROM Package
WHERE service_id = 1 AND availability = 1 AND request_id IS NULL
ORDER BY price;
GO

-- 19. Why store a price on the order AND on the package? [089, 090]
-- The order remembers the agreed price. Editing a package later must not
-- change what a previous customer agreed to pay. The two may still be equal.
SELECT o.order_id, o.price AS agreed_price, p.price AS current_package_price
FROM ServiceOrder AS o
JOIN Package AS p ON p.package_id = o.package_id
WHERE o.order_id = 1;
GO

-- 20. Which offer became contract 1? [094, 095]
-- Switch to a completed project. Job 121 is still open.
-- Several negotiations can have a version 1. Match BOTH columns.
SELECT c.contract_id, o.negotiation_id, o.version_no, o.basis, o.price_or_rate
FROM Contract AS c
JOIN Offer AS o ON o.negotiation_id = c.negotiation_id
               AND o.version_no = c.version_no
WHERE c.contract_id = 1;
GO

-- 21. What fixed-price work was agreed? [102]
-- A contract can be divided into stages, each with its own amount and date.
SELECT stage_no, title, amount, due_on, stage_status
FROM Milestone
WHERE contract_id = 1
ORDER BY stage_no;
GO

-- 22. How much work did the freelancer log on an hourly project? [104, 106]
-- Hours times hourly rate gives the gross amount before fees.
SELECT w.contract_id, t.hours_worked, w.rate,
       t.hours_worked * w.rate AS gross_amount
FROM Timesheet AS t
JOIN WorkWeek AS w ON w.week_id = t.week_id
WHERE w.week_id = 3;
GO

-- PART D. Money, communication and moderation

-- 23. How much did the client pay and the freelancer receive? [103, 110, 133]
-- Escrow holds money until release. This example uses one full release.
-- Client pays 550 + 27.50 = 577.50. Freelancer gets 550 - 55 = 495.
-- A partial refund would need additional calculations.
SELECT base_amount, client_fee, commission,
       base_amount + client_fee AS client_paid,
       base_amount - commission AS freelancer_received
FROM Escrow
WHERE escrow_id = 1;
GO

-- 24. Why does the wallet have a transaction history? [126, 132]
-- The wallet shows today's balance. The history explains individual changes.
-- CASE displays money leaving the wallet as a negative amount.
SELECT TOP (5) t.type, t.direction,
       CASE WHEN t.direction = 'Debit' THEN -t.amount
            ELSE t.amount END AS balance_change
FROM WalletTransaction AS t
JOIN Wallet AS w ON w.wallet_id = t.wallet_id
WHERE w.user_id = 41
ORDER BY t.txn_id DESC;
GO

-- 25. Who sent each message? [143]
-- Sort oldest first to read the conversation in order. The actual app also
-- checks that the signed-in user belongs to this conversation.
SELECT u.display_name, m.body, m.sent_at
FROM Message AS m
JOIN [User] AS u ON u.user_id = m.sender_id
WHERE m.conversation_id = 1
ORDER BY m.sent_at, m.message_id;
GO

-- 26. What number appears beside the bell? [001, 149]
-- No read time has been recorded for an unread notification.
-- Use IS NULL. Comparing with = NULL does not test for a missing value.
SELECT COUNT(*) AS unread
FROM Notification
WHERE user_id = 41 AND read_at IS NULL;
GO

-- 27. What rating does a freelancer have? [027, 119]
-- subject_id is the person reviewed. author_id is the person who wrote it.
-- CAST keeps fractions when averaging integer ratings.
SELECT COUNT(*) AS review_count,
       AVG(CAST(rating AS decimal(4,2))) AS average_rating
FROM Review
WHERE subject_id = 41;
GO

-- 28. What did the administrator decide? [122, 125]
-- A LEFT JOIN keeps disputes that do not have a decision yet.
SELECT TOP (5) d.dispute_id, d.status, r.client_refund_pct, r.notes
FROM Dispute AS d
LEFT JOIN Ruling AS r ON r.dispute_id = d.dispute_id
ORDER BY d.dispute_id DESC;
GO

-- 29. What does an administrator see in the audit log? [184, 185]
-- admin_id identifies an admin record. Use its user_id to find the name.
SELECT TOP (5) u.display_name, a.action_type, a.logged_at
FROM AuditLog AS a
JOIN Admin AS ad ON ad.admin_id = a.admin_id
JOIN [User] AS u ON u.user_id = ad.user_id
ORDER BY a.log_id DESC;
GO

-- PART E. Practice changing data [015, 016, 018, 019, 020, 248]
-- 30. What happens if several changes must succeed or fail together?
-- Select this WHOLE example. The # means the table is temporary.
-- We practice on a copy of one job. No statement writes to the real Job table.
-- A real posting also needs a client, category, description and dates.
IF @@TRANCOUNT > 0 THROW 50001, 'Please use a fresh SSMS window.', 1;

CREATE TABLE #PracticeJob (
    job_id int PRIMARY KEY,
    title nvarchar(180),
    budget decimal(12,2)
);

INSERT INTO #PracticeJob (job_id, title, budget)
SELECT job_id, title, budget FROM Job WHERE job_id = 121;

BEGIN TRANSACTION;

-- INSERT adds a row. There are now two practice jobs.
INSERT INTO #PracticeJob (job_id, title, budget)
VALUES (999, 'Practice project', 500);
SELECT * FROM #PracticeJob;

-- UPDATE changes a row. Without WHERE, both budgets would change.
UPDATE #PracticeJob SET budget = 600 WHERE job_id = 999;
SELECT * FROM #PracticeJob;

-- DELETE removes a row. Remove only the temporary copy of job 121.
DELETE FROM #PracticeJob WHERE job_id = 121;
SELECT * FROM #PracticeJob;

-- ROLLBACK undoes all three changes. COMMIT would keep them.
-- Expected: just the original copy of job 121, with a budget of 950.
ROLLBACK TRANSACTION;
SELECT * FROM #PracticeJob;
DROP TABLE #PracticeJob;
GO

/*
Questions to practice before the discussion

1. Why can one job have three proposals?
   Each proposal has its own primary key. Its job_id can repeat.

2. Why are there six rows in example 09?
   The join makes one row for every proposal/skill pair. Three times two is six.
   Count proposals separately as in 10, or use COUNT(DISTINCT p.proposal_id).

3. Why does an order need a transaction?
   Creating the order, debiting the wallet and recording escrow must succeed
   together. If funds are insufficient, a rollback prevents a half-finished sale.

4. How does the Python backend pass values safely?
   Example 03 uses a named SQL variable for SSMS. Python sends the SQL text
   with ? placeholders and passes values separately through PyODBC.

5. How is removing a bookmark different from closing a job?
   DELETE removes one SavedJob pair. UPDATE changes Job.job_status and keeps
   the posting and its history. Neither operation should erase the job.
*/
