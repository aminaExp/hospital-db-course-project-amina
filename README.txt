HOSPITAL DATA MANAGEMENT SYSTEM (MySQL)
Database Systems course project
Nanjing University of Information Science & Technology
Student: Basma El Asri    Student ID: 202453080044   Tutor: 谈玲 Ling Tan
Date: 2026-12-20
GitHub Repository: https://github.com/aminaExp/hospital-db-course-project-amina
=====================================================================


1. CONTENTS OF THIS ZIP
-----------------------
README.txt                          This file
hospital_db.sql                     Complete MySQL script: schema, sample data,
                                    verification, and performance analysis
Hospital_DB_Course_Report.docx      Course report (Word source)
Hospital_DB_Course_Report.pdf       Course report (PDF; add it after exporting from Word)
Word_Formatting_Steps.txt           How the report was formatted and exported
measurement/benchmark.py            Optional timing script used for Section 4
measurement/benchmark_results.json  Raw measurements used in Tables 5 and 6
measurement/hospital_db_run_output.txt
                                    Full output of running hospital_db.sql once


2. REQUIREMENTS
---------------
- MySQL Community Server 8.0 (tested on 8.0.46, InnoDB, default settings).
  The script uses CHECK constraints (8.0.16+) and EXPLAIN ANALYZE (8.0.18+).
  It is written to also run on MySQL 8.4 LTS, but that version was not tested.
- MariaDB is NOT supported (different EXPLAIN ANALYZE and collation names).
- No application program is required; everything runs in MySQL.


3. HOW TO RUN
-------------
Command line (Windows: open "MySQL 8.0 Command Line Client" or cmd in the zip folder):

    mysql -u root -p < hospital_db.sql

To keep the output in a file:

    mysql -u root -p -t < hospital_db.sql > output.txt

MySQL Workbench:
    File > Open SQL Script > hospital_db.sql, then Query > Execute All (Ctrl+Shift+Enter).
    Workbench shows one result tab per SELECT / EXPLAIN statement.

WARNING: the script begins with DROP DATABASE IF EXISTS hospital_db. It can be run
any number of times and always produces the same result.


4. WHAT THE SCRIPT DOES
-----------------------
Part 1  Creates database hospital_db (utf8mb4) and six InnoDB tables:
        departments, doctors, patients, appointments, medical_records, billing
        with primary keys, foreign keys, UNIQUE and CHECK constraints and a
        generated column (billing.total_amount).
Part 2  Inserts synthetic sample data (max 200 rows per table):
            departments 20   doctors 120   patients 200
            appointments 200   medical_records 200   billing 200
Part 3  Verification: row counts, a referential check, and 7 constraint tests.
        Each test is EXPECTED to be rejected; the procedure try_statement
        catches the error and prints "REJECTED (as expected)".
Part 4  Performance analysis of 4 queries:
            Q1 patient lookup by name
            Q2 daily clinic list for 2026-12-21
            Q3 unpaid bills since 2026-12-01
            Q4 visits per department in November 2026
        Runs EXPLAIN and EXPLAIN ANALYZE, creates 4 composite indexes,
        runs ANALYZE TABLE, then repeats EXPLAIN and EXPLAIN ANALYZE.
        Also shows one case where MySQL chooses not to use an index.


5. EXPECTED RESULTS
-------------------
- 7 of 7 constraint tests rejected (errors 1452, 1062, 3819 x4, 1451).
- Before indexes: all 4 queries use type = ALL (full scan, rows = 200).
- After indexes:  Q1, Q2 type = ref; Q3, Q4 type = range;
                  estimated rows 2, 4, 13 and 47.
- Query times are below 1 ms on any modern PC and will differ from the report.
  Rows examined and the EXPLAIN plans should match exactly.


6. OPTIONAL: REPEATING THE TIMING MEASUREMENTS
----------------------------------------------
The report's timings come from running each query 2,000 times x 5 rounds and
reading averages from performance_schema. To repeat this (Python 3 needed):

    pip install pymysql
    mysql -u root -p < hospital_db.sql
    cd measurement
    python benchmark.py root YOUR_PASSWORD

The script only drops and recreates the four project indexes. It writes
benchmark_results.json and prints a before/after summary.


7. NOTES
--------
- All names, phone numbers, addresses and e-mail addresses are fictitious.
  No real patient data was used.
- The INSERT statements were produced by a small generator with a fixed random
  seed; only the resulting SQL is part of the project.
