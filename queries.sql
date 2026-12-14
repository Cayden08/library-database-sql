-- =====================================================
-- Green Grass Library: analytical and transactional queries
-- Run after schema.sql and loading the data
-- =====================================================

USE green_grass_library;

-- -----------------------------------------------------
-- Q1. How many members have borrowed 'Lonely Dance' more than once?
-- -----------------------------------------------------
SELECT COUNT(*) AS DistinctMembers
FROM (
    SELECT M.MemberID
    FROM Book B, BookCopy BC, LoanRecord LR, Member M
    WHERE B.BookID = BC.BookID
      AND BC.BookID = LR.BookID
      AND BC.CopyNo = LR.CopyNo
      AND LR.MemberID = M.MemberID
      AND B.Title = 'Lonely Dance'
    GROUP BY M.MemberID
    HAVING COUNT(*) > 1
) AS RepeatBorrowers;


-- -----------------------------------------------------
-- Q2. Does member 'M1005' meet the eligibility rules? (as of 1 May 2026)
-- Rules: aged 16 or above, at most 5 late returns in the past 3 years,
-- and at most 1 lost book
-- -----------------------------------------------------
SELECT IF(
    TIMESTAMPDIFF(YEAR, M.DateOfBirth, '2026-05-01 00:00:00') >= 16
    AND (
        SELECT COUNT(*)
        FROM LoanRecord LR
        WHERE LR.MemberID = 'M1005'
          AND LR.ReturnedDateTime > LR.DueDate
          AND LR.ReturnedDateTime >= DATE_SUB('2026-05-01', INTERVAL 3 YEAR)
    ) <= 5
    AND (
        SELECT COUNT(*)
        FROM BookCopy BC, LoanRecord LR
        WHERE BC.BookID = LR.BookID
          AND BC.CopyNo = LR.CopyNo
          AND BC.Status = 'Lost'
          AND LR.MemberID = 'M1005'
    ) <= 1,
    'Eligible',
    'Ineligible'
) AS Eligibility
FROM Member M
WHERE M.MemberID = 'M1005';


-- -----------------------------------------------------
-- Q3. Loan process: member 'M1001' borrows 'Alice and Bob' (B1002)
-- -----------------------------------------------------

-- Step 1a: Has the member reached their tier's borrowing limit?
SELECT COUNT(*) AS CurrentBorrowed,
       MT.BorrowLimit AS BorrowLimit,
       IF(COUNT(*) >= MT.BorrowLimit, 'Limit Reached', 'Below Limit') AS BorrowingLimitStatus
FROM LoanRecord LR, Member M, MembershipTier MT
WHERE LR.MemberID = M.MemberID
  AND M.MembershipTier = MT.TierName
  AND M.MemberID = 'M1001'
  AND LR.ReturnedDateTime IS NULL;

-- Step 1b: Is the member's tier high enough for this book?
SELECT M.MembershipTier AS MemberTier,
       B.MinMemTierToBorrow AS MinTierForBook,
       IF(
           CASE M.MembershipTier
               WHEN 'Basic' THEN 1 WHEN 'Advanced' THEN 2 WHEN 'Premium' THEN 3
           END
           >=
           CASE B.MinMemTierToBorrow
               WHEN 'Basic' THEN 1 WHEN 'Advanced' THEN 2 WHEN 'Premium' THEN 3
           END,
           'Eligible', 'Ineligible'
       ) AS TierEligibility
FROM Member M, Book B
WHERE M.MemberID = 'M1001'
  AND B.BookID = 'B1002';

-- Step 2: Is at least one copy available?
SELECT COUNT(*) AS NoOfAvailableCopies
FROM BookCopy
WHERE BookID = 'B1002'
  AND Status = 'Available';


-- -----------------------------------------------------
-- Q4. Improved Step 3: preventing two staff from issuing the same copy
-- -----------------------------------------------------
-- Problem: if two staff check availability at the same time, both see
-- "1 copy available" and both issue it. Fix: claim the copy in a single
-- conditional UPDATE, so only one request can succeed.

-- Step 3a: Claim exactly one available copy (lowest CopyNo first)
UPDATE BookCopy
SET Status = 'On Loan'
WHERE BookID = 'B1002'
  AND Status = 'Available'
ORDER BY CopyNo ASC
LIMIT 1;

-- Step 3b: Confirm the claim worked
-- 1 = copy claimed, carry on; 0 = another request got it first, stop here
SELECT ROW_COUNT() AS RowsClaimed;

-- Step 3c: Find which copy was claimed (on loan, but no open loan record yet)
SELECT CopyNo
FROM BookCopy
WHERE BookID = 'B1002'
  AND Status = 'On Loan'
  AND CopyNo NOT IN (
      SELECT CopyNo
      FROM LoanRecord
      WHERE BookID = 'B1002'
        AND ReturnedDateTime IS NULL
  );

-- Step 3d: Record the loan using the CopyNo returned by Step 3c (4 in this run)
INSERT INTO LoanRecord (CopyNo, BookID, BorrowedDateTime, DueDate, ReturnedDateTime, MemberID, StaffID)
VALUES (4, 'B1002', NOW(), DATE_ADD(CURDATE(), INTERVAL 14 DAY), NULL, 'M1001', 'S2014');
