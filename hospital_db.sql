-- =====================================================================
--  Hospital Data Management System  (MySQL 8.0)
--  Database Systems course project
--  Nanjing University of Information Science & Technology
--
--  Contents
--    Part 1  Database and table definitions (6 tables, PK / FK / constraints)
--    Part 2  Sample data (<= 200 rows per table)
--    Part 3  Verification queries (row counts, constraint tests)
--    Part 4  Performance analysis: 4 queries, EXPLAIN before and after indexes
--
--  Run:  mysql -u root -p < hospital_db.sql
--  The script drops and recreates the database, so it can be run repeatedly.
--  Tested on MySQL 8.0.46 (InnoDB, utf8mb4).
-- =====================================================================

DROP DATABASE IF EXISTS hospital_db;
CREATE DATABASE hospital_db
  DEFAULT CHARACTER SET utf8mb4
  DEFAULT COLLATE utf8mb4_0900_ai_ci;
USE hospital_db;

SET NAMES utf8mb4;

-- =====================================================================
--  PART 1  TABLE DEFINITIONS
--  Creation order follows the foreign key dependencies:
--  departments -> doctors -> patients -> appointments -> medical_records -> billing
-- =====================================================================

-- 1. departments: clinical departments of the hospital
CREATE TABLE departments (
    dept_id           SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
    dept_name         VARCHAR(60)  NOT NULL,
    building          VARCHAR(60)  NOT NULL,
    floor_no          TINYINT      NOT NULL,
    phone             VARCHAR(20)  NOT NULL,
    established_year  SMALLINT     NOT NULL,
    CONSTRAINT pk_departments PRIMARY KEY (dept_id),
    CONSTRAINT uq_dept_name   UNIQUE (dept_name),
    CONSTRAINT ck_dept_floor  CHECK (floor_no BETWEEN -2 AND 30),
    CONSTRAINT ck_dept_year   CHECK (established_year BETWEEN 1900 AND 2100)
) ENGINE = InnoDB COMMENT = 'Clinical departments';

-- 2. doctors: each doctor belongs to exactly one department
CREATE TABLE doctors (
    doctor_id         INT UNSIGNED NOT NULL AUTO_INCREMENT,
    dept_id           SMALLINT UNSIGNED NOT NULL,
    last_name         VARCHAR(30)  NOT NULL,
    first_name        VARCHAR(30)  NOT NULL,
    gender            CHAR(1)      NOT NULL,
    title             VARCHAR(30)  NOT NULL,
    phone             VARCHAR(20)  NOT NULL,
    email             VARCHAR(100) NOT NULL,
    hire_date         DATE         NOT NULL,
    consultation_fee  DECIMAL(8,2) NOT NULL,
    CONSTRAINT pk_doctors        PRIMARY KEY (doctor_id),
    CONSTRAINT uq_doctor_phone   UNIQUE (phone),
    CONSTRAINT uq_doctor_email   UNIQUE (email),
    CONSTRAINT fk_doctor_dept    FOREIGN KEY (dept_id) REFERENCES departments (dept_id)
                                 ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_doctor_gender  CHECK (gender IN ('M', 'F')),
    CONSTRAINT ck_doctor_title   CHECK (title IN ('Chief Physician', 'Associate Chief Physician',
                                                  'Attending Physician', 'Resident Physician')),
    CONSTRAINT ck_doctor_fee     CHECK (consultation_fee > 0)
) ENGINE = InnoDB COMMENT = 'Medical staff';

-- 3. patients: registered patients
CREATE TABLE patients (
    patient_id        INT UNSIGNED NOT NULL AUTO_INCREMENT,
    last_name         VARCHAR(30)  NOT NULL,
    first_name        VARCHAR(30)  NOT NULL,
    gender            CHAR(1)      NOT NULL,
    date_of_birth     DATE         NOT NULL,
    phone             VARCHAR(20)  NOT NULL,
    address           VARCHAR(150) NULL,
    blood_type        VARCHAR(3)   NULL,
    insurance_type    VARCHAR(30)  NOT NULL DEFAULT 'Self-pay',
    registered_at     DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_patients        PRIMARY KEY (patient_id),
    CONSTRAINT uq_patient_phone   UNIQUE (phone),
    CONSTRAINT ck_patient_gender  CHECK (gender IN ('M', 'F')),
    CONSTRAINT ck_patient_blood   CHECK (blood_type IN ('A+','A-','B+','B-','AB+','AB-','O+','O-')),
    CONSTRAINT ck_patient_ins     CHECK (insurance_type IN ('Urban Employee', 'Urban-Rural Resident',
                                                            'Commercial', 'Self-pay')),
    CONSTRAINT ck_patient_dob     CHECK (date_of_birth >= '1900-01-01')
) ENGINE = InnoDB COMMENT = 'Registered patients';

-- 4. appointments: outpatient bookings (patient x doctor x time slot)
CREATE TABLE appointments (
    appointment_id    INT UNSIGNED NOT NULL AUTO_INCREMENT,
    patient_id        INT UNSIGNED NOT NULL,
    doctor_id         INT UNSIGNED NOT NULL,
    appointment_date  DATE         NOT NULL,
    appointment_time  TIME         NOT NULL,
    status            VARCHAR(12)  NOT NULL DEFAULT 'Scheduled',
    reason            VARCHAR(100) NULL,
    created_at        DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_appointments    PRIMARY KEY (appointment_id),
    -- a doctor cannot be booked twice for the same slot
    CONSTRAINT uq_doctor_slot     UNIQUE (doctor_id, appointment_date, appointment_time),
    CONSTRAINT fk_appt_patient    FOREIGN KEY (patient_id) REFERENCES patients (patient_id)
                                  ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_appt_doctor     FOREIGN KEY (doctor_id)  REFERENCES doctors (doctor_id)
                                  ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_appt_status     CHECK (status IN ('Scheduled', 'Completed', 'Cancelled', 'No-show')),
    CONSTRAINT ck_appt_hours      CHECK (appointment_time BETWEEN '07:30:00' AND '17:30:00')
) ENGINE = InnoDB COMMENT = 'Outpatient appointments';

-- 5. medical_records: one record per consultation.
--    appointment_id is NULL for walk-in and emergency visits; when present it is UNIQUE,
--    so one appointment produces at most one record.
CREATE TABLE medical_records (
    record_id         INT UNSIGNED NOT NULL AUTO_INCREMENT,
    patient_id        INT UNSIGNED NOT NULL,
    doctor_id         INT UNSIGNED NOT NULL,
    appointment_id    INT UNSIGNED NULL,
    visit_date        DATE         NOT NULL,
    diagnosis         VARCHAR(100) NOT NULL,
    icd10_code        VARCHAR(8)   NOT NULL,
    prescription      VARCHAR(200) NULL,
    CONSTRAINT pk_medical_records PRIMARY KEY (record_id),
    CONSTRAINT uq_record_appt     UNIQUE (appointment_id),
    CONSTRAINT fk_record_patient  FOREIGN KEY (patient_id)     REFERENCES patients (patient_id)
                                  ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_record_doctor   FOREIGN KEY (doctor_id)      REFERENCES doctors (doctor_id)
                                  ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_record_appt     FOREIGN KEY (appointment_id) REFERENCES appointments (appointment_id)
                                  ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE = InnoDB COMMENT = 'Consultation and diagnosis records';

-- 6. billing: one bill per medical record; total is a stored generated column
CREATE TABLE billing (
    bill_id           INT UNSIGNED NOT NULL AUTO_INCREMENT,
    record_id         INT UNSIGNED NOT NULL,
    bill_date         DATE         NOT NULL,
    consultation_fee  DECIMAL(10,2) NOT NULL DEFAULT 0,
    medicine_fee      DECIMAL(10,2) NOT NULL DEFAULT 0,
    test_fee          DECIMAL(10,2) NOT NULL DEFAULT 0,
    total_amount      DECIMAL(10,2) AS (consultation_fee + medicine_fee + test_fee) STORED,
    insurance_covered DECIMAL(10,2) NOT NULL DEFAULT 0,
    payment_status    VARCHAR(15)  NOT NULL DEFAULT 'Unpaid',
    payment_method    VARCHAR(20)  NULL,
    paid_at           DATETIME     NULL,
    CONSTRAINT pk_billing         PRIMARY KEY (bill_id),
    CONSTRAINT uq_bill_record     UNIQUE (record_id),
    CONSTRAINT fk_bill_record     FOREIGN KEY (record_id) REFERENCES medical_records (record_id)
                                  ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_bill_fees       CHECK (consultation_fee >= 0 AND medicine_fee >= 0 AND test_fee >= 0),
    CONSTRAINT ck_bill_insurance  CHECK (insurance_covered >= 0
                                         AND insurance_covered <= consultation_fee + medicine_fee + test_fee),
    CONSTRAINT ck_bill_status     CHECK (payment_status IN ('Paid', 'Unpaid', 'Partially Paid')),
    CONSTRAINT ck_bill_method     CHECK (payment_method IN ('Cash', 'Bank Card', 'WeChat Pay',
                                                            'Alipay', 'Medical Insurance')),
    -- an unpaid bill has no payment method or payment time
    CONSTRAINT ck_bill_paid       CHECK ((payment_status = 'Unpaid' AND payment_method IS NULL AND paid_at IS NULL)
                                         OR (payment_status <> 'Unpaid' AND payment_method IS NOT NULL
                                             AND paid_at IS NOT NULL))
) ENGINE = InnoDB COMMENT = 'Patient bills';

-- =====================================================================
--  PART 2  SAMPLE DATA
--  departments 20, doctors 120, patients 200,
--  appointments 200, medical_records 200, billing 200
--  (All names, phone numbers and e-mail addresses are synthetic.)
-- =====================================================================

-- departments (20 rows)
INSERT INTO departments (dept_id, dept_name, building, floor_no, phone, established_year) VALUES
  (1, 'Cardiology', 'Inpatient Building A', 5, '025-83710001', 2003),
  (2, 'Neurology', 'Inpatient Building A', 6, '025-83710002', 1956),
  (3, 'Respiratory Medicine', 'Inpatient Building A', 4, '025-83710003', 2003),
  (4, 'Gastroenterology', 'Inpatient Building A', 3, '025-83710004', 1956),
  (5, 'Endocrinology', 'Outpatient Building', 3, '025-83710005', 1985),
  (6, 'Nephrology', 'Inpatient Building B', 4, '025-83710006', 1992),
  (7, 'General Surgery', 'Surgical Building', 2, '025-83710007', 2003),
  (8, 'Orthopaedics', 'Surgical Building', 3, '025-83710008', 1985),
  (9, 'Neurosurgery', 'Surgical Building', 4, '025-83710009', 1978),
  (10, 'Urology', 'Surgical Building', 5, '025-83710010', 2003),
  (11, 'Obstetrics and Gynaecology', 'Women and Children Building', 2, '025-83710011', 1985),
  (12, 'Paediatrics', 'Women and Children Building', 3, '025-83710012', 2003),
  (13, 'Ophthalmology', 'Outpatient Building', 4, '025-83710013', 1956),
  (14, 'Otolaryngology (ENT)', 'Outpatient Building', 4, '025-83710014', 2003),
  (15, 'Dermatology', 'Outpatient Building', 5, '025-83710015', 1978),
  (16, 'Stomatology', 'Outpatient Building', 2, '025-83710016', 2003),
  (17, 'Emergency Medicine', 'Emergency Building', 1, '025-83710017', 1956),
  (18, 'Oncology', 'Inpatient Building B', 6, '025-83710018', 2010),
  (19, 'Rehabilitation Medicine', 'Inpatient Building B', 2, '025-83710019', 1985),
  (20, 'Traditional Chinese Medicine', 'Outpatient Building', 6, '025-83710020', 1978);

-- doctors (120 rows, 6 per department)
INSERT INTO doctors (doctor_id, dept_id, last_name, first_name, gender, title, phone, email, hire_date, consultation_fee) VALUES
  (1, 1, 'Cheng', 'Yu', 'M', 'Chief Physician', '15832713183', 'yu.cheng001@nj-hospital.example.cn', '2003-11-19', 50.00),
  (2, 1, 'Zhou', 'Wei', 'M', 'Associate Chief Physician', '15871302405', 'wei.zhou002@nj-hospital.example.cn', '2005-06-20', 35.00),
  (3, 1, 'Hu', 'Mei', 'F', 'Attending Physician', '18608873711', 'mei.hu003@nj-hospital.example.cn', '2013-09-21', 20.00),
  (4, 1, 'Huang', 'Yan', 'F', 'Attending Physician', '18644703628', 'yan.huang004@nj-hospital.example.cn', '2020-11-17', 20.00),
  (5, 1, 'Tang', 'Shan', 'F', 'Resident Physician', '17718259202', 'shan.tang005@nj-hospital.example.cn', '2021-05-17', 10.00),
  (6, 1, 'Hu', 'Junjie', 'M', 'Resident Physician', '17702718284', 'junjie.hu006@nj-hospital.example.cn', '2020-08-16', 10.00),
  (7, 2, 'Luo', 'Long', 'M', 'Chief Physician', '15244768089', 'long.luo007@nj-hospital.example.cn', '2003-08-22', 50.00),
  (8, 2, 'Xie', 'Na', 'F', 'Associate Chief Physician', '18687117921', 'na.xie008@nj-hospital.example.cn', '2008-06-18', 35.00),
  (9, 2, 'Chen', 'Xia', 'F', 'Attending Physician', '13923601936', 'xia.chen009@nj-hospital.example.cn', '2015-12-28', 20.00),
  (10, 2, 'Song', 'Yuxuan', 'F', 'Attending Physician', '18660960554', 'yuxuan.song010@nj-hospital.example.cn', '2014-09-30', 20.00),
  (11, 2, 'Ma', 'Li', 'F', 'Resident Physician', '13931970998', 'li.ma011@nj-hospital.example.cn', '2022-10-15', 10.00),
  (12, 2, 'Cai', 'Min', 'F', 'Resident Physician', '15169318958', 'min.cai012@nj-hospital.example.cn', '2025-07-27', 10.00),
  (13, 3, 'Cai', 'Tao', 'M', 'Chief Physician', '13944187303', 'tao.cai013@nj-hospital.example.cn', '1996-01-11', 50.00),
  (14, 3, 'Yang', 'Peng', 'M', 'Associate Chief Physician', '15850701479', 'peng.yang014@nj-hospital.example.cn', '2013-11-06', 35.00),
  (15, 3, 'Luo', 'Wenjing', 'F', 'Attending Physician', '13916193910', 'wenjing.luo015@nj-hospital.example.cn', '2020-12-26', 20.00),
  (16, 3, 'Xu', 'Tao', 'M', 'Attending Physician', '13939716922', 'tao.xu016@nj-hospital.example.cn', '2016-02-20', 20.00),
  (17, 3, 'Yuan', 'Dan', 'F', 'Resident Physician', '13949762544', 'dan.yuan017@nj-hospital.example.cn', '2023-07-13', 10.00),
  (18, 3, 'Yang', 'Ning', 'F', 'Resident Physician', '13971391939', 'ning.yang018@nj-hospital.example.cn', '2020-07-08', 10.00),
  (19, 4, 'Xiao', 'Lei', 'M', 'Chief Physician', '18029741372', 'lei.xiao019@nj-hospital.example.cn', '2002-12-18', 50.00),
  (20, 4, 'Huang', 'Mei', 'F', 'Associate Chief Physician', '17795285273', 'mei.huang020@nj-hospital.example.cn', '2013-09-09', 35.00),
  (21, 4, 'Zhou', 'Dan', 'F', 'Attending Physician', '19928393884', 'dan.zhou021@nj-hospital.example.cn', '2016-01-14', 20.00),
  (22, 4, 'Feng', 'Zhiwei', 'M', 'Attending Physician', '18777249807', 'zhiwei.feng022@nj-hospital.example.cn', '2013-09-08', 20.00),
  (23, 4, 'Xiao', 'Bin', 'M', 'Resident Physician', '18636446075', 'bin.xiao023@nj-hospital.example.cn', '2025-06-17', 10.00),
  (24, 4, 'Guo', 'Xue', 'F', 'Resident Physician', '15259127570', 'xue.guo024@nj-hospital.example.cn', '2021-02-09', 10.00),
  (25, 5, 'Chen', 'Ting', 'F', 'Chief Physician', '15826962820', 'ting.chen025@nj-hospital.example.cn', '1996-02-21', 50.00),
  (26, 5, 'Cao', 'Junjie', 'M', 'Associate Chief Physician', '19966022085', 'junjie.cao026@nj-hospital.example.cn', '2011-03-03', 35.00),
  (27, 5, 'Sun', 'Ruoxi', 'F', 'Attending Physician', '17718994741', 'ruoxi.sun027@nj-hospital.example.cn', '2015-11-24', 20.00),
  (28, 5, 'Guo', 'Lin', 'F', 'Attending Physician', '18640651358', 'lin.guo028@nj-hospital.example.cn', '2012-04-22', 20.00),
  (29, 5, 'Huang', 'Chao', 'M', 'Resident Physician', '13927940599', 'chao.huang029@nj-hospital.example.cn', '2024-08-19', 10.00),
  (30, 5, 'Feng', 'Ruoxi', 'F', 'Resident Physician', '13883334509', 'ruoxi.feng030@nj-hospital.example.cn', '2024-01-21', 10.00),
  (31, 6, 'Wang', 'Na', 'F', 'Chief Physician', '18749134322', 'na.wang031@nj-hospital.example.cn', '2003-08-15', 50.00),
  (32, 6, 'Zhu', 'Fei', 'M', 'Associate Chief Physician', '19988134776', 'fei.zhu032@nj-hospital.example.cn', '2005-10-07', 35.00),
  (33, 6, 'Dong', 'Kai', 'M', 'Attending Physician', '19967351385', 'kai.dong033@nj-hospital.example.cn', '2013-07-31', 20.00),
  (34, 6, 'Yuan', 'Yuxuan', 'F', 'Attending Physician', '13966142808', 'yuxuan.yuan034@nj-hospital.example.cn', '2012-06-03', 20.00),
  (35, 6, 'Wu', 'Chao', 'M', 'Resident Physician', '18610436751', 'chao.wu035@nj-hospital.example.cn', '2022-04-12', 10.00),
  (36, 6, 'Peng', 'Kai', 'M', 'Resident Physician', '19998541780', 'kai.peng036@nj-hospital.example.cn', '2021-11-19', 10.00),
  (37, 7, 'Zhu', 'Shuang', 'F', 'Chief Physician', '19924740909', 'shuang.zhu037@nj-hospital.example.cn', '1997-08-07', 50.00),
  (38, 7, 'Yuan', 'Yan', 'F', 'Associate Chief Physician', '15243146814', 'yan.yuan038@nj-hospital.example.cn', '2014-06-17', 35.00),
  (39, 7, 'Sun', 'Hong', 'F', 'Attending Physician', '13972127718', 'hong.sun039@nj-hospital.example.cn', '2013-10-28', 20.00),
  (40, 7, 'Yang', 'Fang', 'F', 'Attending Physician', '13932130264', 'fang.yang040@nj-hospital.example.cn', '2012-06-06', 20.00),
  (41, 7, 'Li', 'Jun', 'M', 'Resident Physician', '13970413207', 'jun.li041@nj-hospital.example.cn', '2020-09-04', 10.00),
  (42, 7, 'Jiang', 'Jie', 'M', 'Resident Physician', '18617165382', 'jie.jiang042@nj-hospital.example.cn', '2024-07-11', 10.00),
  (43, 8, 'Yang', 'Jun', 'M', 'Chief Physician', '15248130472', 'jun.yang043@nj-hospital.example.cn', '1995-09-03', 50.00),
  (44, 8, 'Lin', 'Hao', 'M', 'Associate Chief Physician', '13863163029', 'hao.lin044@nj-hospital.example.cn', '2006-06-16', 35.00),
  (45, 8, 'Xiao', 'Zhen', 'M', 'Attending Physician', '19959909681', 'zhen.xiao045@nj-hospital.example.cn', '2020-01-26', 20.00),
  (46, 8, 'Zheng', 'Yue', 'F', 'Attending Physician', '18022944974', 'yue.zheng046@nj-hospital.example.cn', '2021-01-14', 20.00),
  (47, 8, 'Cao', 'Min', 'F', 'Resident Physician', '15164534386', 'min.cao047@nj-hospital.example.cn', '2024-02-12', 10.00),
  (48, 8, 'Li', 'Xia', 'F', 'Resident Physician', '13912883675', 'xia.li048@nj-hospital.example.cn', '2021-07-14', 10.00),
  (49, 9, 'Xie', 'Zhiwei', 'M', 'Chief Physician', '18602104247', 'zhiwei.xie049@nj-hospital.example.cn', '1999-12-17', 50.00),
  (50, 9, 'Zheng', 'Haoran', 'M', 'Associate Chief Physician', '18786042795', 'haoran.zheng050@nj-hospital.example.cn', '2011-03-29', 35.00),
  (51, 9, 'Wu', 'Hui', 'M', 'Attending Physician', '15168454672', 'hui.wu051@nj-hospital.example.cn', '2015-06-20', 20.00),
  (52, 9, 'Liu', 'Lan', 'F', 'Attending Physician', '19950006189', 'lan.liu052@nj-hospital.example.cn', '2016-11-10', 20.00),
  (53, 9, 'Li', 'Wenbo', 'M', 'Resident Physician', '17793183855', 'wenbo.li053@nj-hospital.example.cn', '2025-03-24', 10.00),
  (54, 9, 'Guo', 'Jing', 'F', 'Resident Physician', '15252538954', 'jing.guo054@nj-hospital.example.cn', '2024-11-25', 10.00),
  (55, 10, 'He', 'Mei', 'F', 'Chief Physician', '18748639704', 'mei.he055@nj-hospital.example.cn', '1995-03-18', 50.00),
  (56, 10, 'Zhu', 'Meiling', 'F', 'Associate Chief Physician', '18037098925', 'meiling.zhu056@nj-hospital.example.cn', '2005-01-20', 35.00),
  (57, 10, 'Lu', 'Juan', 'F', 'Attending Physician', '18642845843', 'juan.lu057@nj-hospital.example.cn', '2017-07-13', 20.00),
  (58, 10, 'Guo', 'Hui', 'M', 'Attending Physician', '13959046830', 'hui.guo058@nj-hospital.example.cn', '2013-04-19', 20.00),
  (59, 10, 'Chen', 'Wei', 'M', 'Resident Physician', '17789934253', 'wei.chen059@nj-hospital.example.cn', '2023-05-02', 10.00),
  (60, 10, 'Feng', 'Jing', 'F', 'Resident Physician', '15204902593', 'jing.feng060@nj-hospital.example.cn', '2023-05-26', 10.00),
  (61, 11, 'Ma', 'Zhen', 'M', 'Chief Physician', '18688630347', 'zhen.ma061@nj-hospital.example.cn', '2003-03-01', 50.00),
  (62, 11, 'Liang', 'Lei', 'M', 'Associate Chief Physician', '15240712336', 'lei.liang062@nj-hospital.example.cn', '2010-11-14', 35.00),
  (63, 11, 'Wu', 'Gang', 'M', 'Attending Physician', '13898837849', 'gang.wu063@nj-hospital.example.cn', '2014-06-10', 20.00),
  (64, 11, 'Yu', 'Yaqi', 'F', 'Attending Physician', '18010740389', 'yaqi.yu064@nj-hospital.example.cn', '2014-07-31', 20.00),
  (65, 11, 'Song', 'Wei', 'M', 'Resident Physician', '15103943304', 'wei.song065@nj-hospital.example.cn', '2020-08-02', 10.00),
  (66, 11, 'Wang', 'Hui', 'M', 'Resident Physician', '15200756445', 'hui.wang066@nj-hospital.example.cn', '2022-06-12', 10.00),
  (67, 12, 'Deng', 'Yan', 'F', 'Chief Physician', '18060394573', 'yan.deng067@nj-hospital.example.cn', '2000-01-06', 50.00),
  (68, 12, 'Peng', 'Gang', 'M', 'Associate Chief Physician', '15828607888', 'gang.peng068@nj-hospital.example.cn', '2010-05-14', 35.00),
  (69, 12, 'Han', 'Zihan', 'M', 'Attending Physician', '18698590543', 'zihan.han069@nj-hospital.example.cn', '2015-07-02', 20.00),
  (70, 12, 'Zhu', 'Xiaoyu', 'F', 'Attending Physician', '13811963184', 'xiaoyu.zhu070@nj-hospital.example.cn', '2020-06-27', 20.00),
  (71, 12, 'Guo', 'Juan', 'F', 'Resident Physician', '13803290764', 'juan.guo071@nj-hospital.example.cn', '2024-11-28', 10.00),
  (72, 12, 'Tang', 'Jianguo', 'M', 'Resident Physician', '13972799686', 'jianguo.tang072@nj-hospital.example.cn', '2024-12-12', 10.00),
  (73, 13, 'Ma', 'Xiang', 'M', 'Chief Physician', '19905624110', 'xiang.ma073@nj-hospital.example.cn', '1996-04-22', 50.00),
  (74, 13, 'Yang', 'Jie', 'M', 'Associate Chief Physician', '15115283165', 'jie.yang074@nj-hospital.example.cn', '2010-01-17', 35.00),
  (75, 13, 'Chen', 'Xinyi', 'F', 'Attending Physician', '19928848820', 'xinyi.chen075@nj-hospital.example.cn', '2014-11-28', 20.00),
  (76, 13, 'Liu', 'Junjie', 'M', 'Attending Physician', '13891224046', 'junjie.liu076@nj-hospital.example.cn', '2016-06-29', 20.00),
  (77, 13, 'Han', 'Xiaoyu', 'F', 'Resident Physician', '18771079331', 'xiaoyu.han077@nj-hospital.example.cn', '2023-01-28', 10.00),
  (78, 13, 'Liu', 'Yaqi', 'F', 'Resident Physician', '15285327783', 'yaqi.liu078@nj-hospital.example.cn', '2024-08-20', 10.00),
  (79, 14, 'He', 'Chao', 'M', 'Chief Physician', '13945637721', 'chao.he079@nj-hospital.example.cn', '1996-02-21', 50.00),
  (80, 14, 'Xiao', 'Gang', 'M', 'Associate Chief Physician', '13861604350', 'gang.xiao080@nj-hospital.example.cn', '2005-03-19', 35.00),
  (81, 14, 'Liu', 'Dan', 'F', 'Attending Physician', '15181899021', 'dan.liu081@nj-hospital.example.cn', '2016-08-28', 20.00),
  (82, 14, 'Wang', 'Long', 'M', 'Attending Physician', '18078092863', 'long.wang082@nj-hospital.example.cn', '2016-04-20', 20.00),
  (83, 14, 'Chen', 'Shuang', 'F', 'Resident Physician', '13852955356', 'shuang.chen083@nj-hospital.example.cn', '2024-01-09', 10.00),
  (84, 14, 'Zhu', 'Na', 'F', 'Resident Physician', '13905248650', 'na.zhu084@nj-hospital.example.cn', '2022-06-08', 10.00),
  (85, 15, 'Li', 'Ming', 'M', 'Chief Physician', '17701737043', 'ming.li085@nj-hospital.example.cn', '1995-04-07', 50.00),
  (86, 15, 'Zhu', 'Zihan', 'M', 'Associate Chief Physician', '13970227743', 'zihan.zhu086@nj-hospital.example.cn', '2009-12-31', 35.00),
  (87, 15, 'Li', 'Qian', 'F', 'Attending Physician', '13857588938', 'qian.li087@nj-hospital.example.cn', '2019-02-04', 20.00),
  (88, 15, 'Ma', 'Bin', 'M', 'Attending Physician', '13818092554', 'bin.ma088@nj-hospital.example.cn', '2015-04-27', 20.00),
  (89, 15, 'Lin', 'Wenbo', 'M', 'Resident Physician', '15203895095', 'wenbo.lin089@nj-hospital.example.cn', '2022-12-31', 10.00),
  (90, 15, 'Chen', 'Yuxuan', 'F', 'Resident Physician', '15133823931', 'yuxuan.chen090@nj-hospital.example.cn', '2025-04-12', 10.00),
  (91, 16, 'Liang', 'Lin', 'F', 'Chief Physician', '18655388299', 'lin.liang091@nj-hospital.example.cn', '2002-12-28', 50.00),
  (92, 16, 'Li', 'Qian', 'F', 'Associate Chief Physician', '13901800116', 'qian.li092@nj-hospital.example.cn', '2007-12-08', 35.00),
  (93, 16, 'Guo', 'Jie', 'M', 'Attending Physician', '15880767781', 'jie.guo093@nj-hospital.example.cn', '2020-03-10', 20.00),
  (94, 16, 'Deng', 'Ning', 'F', 'Attending Physician', '18741433601', 'ning.deng094@nj-hospital.example.cn', '2015-07-21', 20.00),
  (95, 16, 'Jiang', 'Lan', 'F', 'Resident Physician', '15874007037', 'lan.jiang095@nj-hospital.example.cn', '2025-02-26', 10.00),
  (96, 16, 'Liang', 'Ruoxi', 'F', 'Resident Physician', '13813923958', 'ruoxi.liang096@nj-hospital.example.cn', '2023-11-27', 10.00),
  (97, 17, 'Cai', 'Wenjing', 'F', 'Chief Physician', '15215506764', 'wenjing.cai097@nj-hospital.example.cn', '2004-01-31', 50.00),
  (98, 17, 'Xie', 'Ming', 'M', 'Associate Chief Physician', '15238786043', 'ming.xie098@nj-hospital.example.cn', '2006-12-08', 35.00),
  (99, 17, 'Zhang', 'Li', 'F', 'Attending Physician', '13909183594', 'li.zhang099@nj-hospital.example.cn', '2019-02-26', 20.00),
  (100, 17, 'Xu', 'Tianyu', 'M', 'Attending Physician', '15143585341', 'tianyu.xu100@nj-hospital.example.cn', '2021-11-01', 20.00),
  (101, 17, 'Tang', 'Min', 'F', 'Resident Physician', '18036163638', 'min.tang101@nj-hospital.example.cn', '2023-08-29', 10.00),
  (102, 17, 'Liang', 'Hao', 'M', 'Resident Physician', '13866955393', 'hao.liang102@nj-hospital.example.cn', '2025-02-12', 10.00),
  (103, 18, 'Li', 'Tianyu', 'M', 'Chief Physician', '19967474095', 'tianyu.li103@nj-hospital.example.cn', '2000-08-02', 50.00),
  (104, 18, 'Cai', 'Yong', 'M', 'Associate Chief Physician', '19966834726', 'yong.cai104@nj-hospital.example.cn', '2012-11-05', 35.00),
  (105, 18, 'Song', 'Dan', 'F', 'Attending Physician', '18755977839', 'dan.song105@nj-hospital.example.cn', '2013-06-19', 20.00),
  (106, 18, 'Guo', 'Lin', 'F', 'Attending Physician', '19915482000', 'lin.guo106@nj-hospital.example.cn', '2014-12-05', 20.00),
  (107, 18, 'Feng', 'Ning', 'F', 'Resident Physician', '15849085279', 'ning.feng107@nj-hospital.example.cn', '2024-04-30', 10.00),
  (108, 18, 'Zheng', 'Li', 'F', 'Resident Physician', '17749867655', 'li.zheng108@nj-hospital.example.cn', '2020-10-10', 10.00),
  (109, 19, 'Jiang', 'Xiaoyu', 'F', 'Chief Physician', '15833518075', 'xiaoyu.jiang109@nj-hospital.example.cn', '2002-09-05', 50.00),
  (110, 19, 'Feng', 'Yu', 'M', 'Associate Chief Physician', '18676945938', 'yu.feng110@nj-hospital.example.cn', '2009-11-21', 35.00),
  (111, 19, 'Liang', 'Na', 'F', 'Attending Physician', '17734575266', 'na.liang111@nj-hospital.example.cn', '2021-08-06', 20.00),
  (112, 19, 'Han', 'Haoran', 'M', 'Attending Physician', '17749251965', 'haoran.han112@nj-hospital.example.cn', '2018-10-25', 20.00),
  (113, 19, 'Guo', 'Long', 'M', 'Resident Physician', '18786335002', 'long.guo113@nj-hospital.example.cn', '2021-03-24', 10.00),
  (114, 19, 'Cai', 'Jun', 'M', 'Resident Physician', '17782908420', 'jun.cai114@nj-hospital.example.cn', '2023-01-18', 10.00),
  (115, 20, 'Hu', 'Zhen', 'M', 'Chief Physician', '15183000862', 'zhen.hu115@nj-hospital.example.cn', '1995-05-23', 50.00),
  (116, 20, 'Hu', 'Lin', 'F', 'Associate Chief Physician', '15854526793', 'lin.hu116@nj-hospital.example.cn', '2011-02-16', 35.00),
  (117, 20, 'Li', 'Li', 'F', 'Attending Physician', '15285326423', 'li.li117@nj-hospital.example.cn', '2017-09-26', 20.00),
  (118, 20, 'Yang', 'Na', 'F', 'Attending Physician', '18681246047', 'na.yang118@nj-hospital.example.cn', '2014-05-25', 20.00),
  (119, 20, 'Huang', 'Lei', 'M', 'Resident Physician', '15106681906', 'lei.huang119@nj-hospital.example.cn', '2022-08-20', 10.00),
  (120, 20, 'Cheng', 'Na', 'F', 'Resident Physician', '18748393800', 'na.cheng120@nj-hospital.example.cn', '2023-11-14', 10.00);

-- patients (200 rows)
INSERT INTO patients (patient_id, last_name, first_name, gender, date_of_birth, phone, address, blood_type, insurance_type, registered_at) VALUES
  (1, 'Zhu', 'Dan', 'F', '2020-04-29', '18056711327', '181 Beijing W Rd, Xuanwu District, Nanjing', 'A-', 'Urban Employee', '2026-06-06 12:45:00'),
  (2, 'Guo', 'Yu', 'M', '1962-08-24', '15855668599', '393 Taiping Rd, Liuhe District, Nanjing', 'AB+', 'Urban-Rural Resident', '2023-09-23 15:00:00'),
  (3, 'Cai', 'Fang', 'F', '1978-09-08', '15253382642', '46 Hanzhong Rd, Qinhuai District, Nanjing', 'A+', 'Urban Employee', '2025-03-29 11:30:00'),
  (4, 'Cao', 'Juan', 'F', '1949-07-05', '17778197304', '45 Xianlin Ave, Xuanwu District, Nanjing', 'O+', 'Urban Employee', '2021-01-08 15:00:00'),
  (5, 'Lin', 'Wenbo', 'M', '1949-07-22', '15282725399', '98 Hanzhong Rd, Yuhuatai District, Nanjing', 'O+', 'Self-pay', '2024-02-23 13:30:00'),
  (6, 'Li', 'Gang', 'M', '1972-06-15', '19989303391', '18 Hanzhong Rd, Gulou District, Nanjing', 'O-', 'Urban Employee', '2018-04-25 13:00:00'),
  (7, 'Guo', 'Qiang', 'M', '1990-04-23', '18660688981', '335 Ninghai Rd, Qinhuai District, Nanjing', 'A+', 'Urban Employee', '2021-08-29 12:45:00'),
  (8, 'Dong', 'Xue', 'F', '2002-09-12', '13984890832', '130 Beijing W Rd, Qixia District, Nanjing', 'O+', 'Urban-Rural Resident', '2020-10-24 11:00:00'),
  (9, 'Xie', 'Shan', 'F', '1945-02-09', '15813441349', '243 Ninghai Rd, Xuanwu District, Nanjing', 'O+', 'Urban Employee', '2018-04-09 08:45:00'),
  (10, 'Zhu', 'Ying', 'F', '1952-08-28', '13804624857', '127 Zhongshan Rd, Qixia District, Nanjing', 'O+', 'Urban-Rural Resident', '2019-12-22 15:15:00'),
  (11, 'Feng', 'Lin', 'F', '2021-06-02', '17732645095', '68 Ninghai Rd, Yuhuatai District, Nanjing', 'A+', 'Urban Employee', '2019-08-05 12:30:00'),
  (12, 'Tang', 'Dan', 'F', '1942-07-08', '18069360489', '113 Mochou Rd, Jiangning District, Nanjing', 'A+', 'Urban Employee', '2018-05-26 15:15:00'),
  (13, 'Zhao', 'Meiling', 'F', '1950-11-22', '19903696160', '251 Taiping Rd, Gaochun District, Nanjing', 'A+', 'Urban Employee', '2023-04-27 11:45:00'),
  (14, 'Zhang', 'Hao', 'M', '1991-10-14', '18728061705', '23 Hongwu Rd, Xuanwu District, Nanjing', 'O+', 'Urban-Rural Resident', '2019-06-15 10:15:00'),
  (15, 'Jiang', 'Xiang', 'M', '1960-07-04', '15231695083', '250 Hanzhong Rd, Yuhuatai District, Nanjing', 'B+', 'Urban-Rural Resident', '2020-12-07 08:45:00'),
  (16, 'Li', 'Yuxuan', 'F', '1959-07-30', '13938584593', '107 Shuanglong Ave, Qinhuai District, Nanjing', 'B+', 'Self-pay', '2019-12-14 09:15:00'),
  (17, 'Li', 'Xiaoyu', 'F', '2012-12-20', '18069257244', '66 Longpan Rd, Xuanwu District, Nanjing', 'A-', 'Urban-Rural Resident', '2024-06-28 12:15:00'),
  (18, 'Lin', 'Lan', 'F', '1983-02-14', '15266259833', '350 Longpan Rd, Qixia District, Nanjing', 'O+', 'Urban Employee', '2019-11-26 08:45:00'),
  (19, 'Xu', 'Ying', 'F', '2014-10-04', '18784440017', '224 Longpan Rd, Qinhuai District, Nanjing', 'O-', 'Commercial', '2023-11-25 16:15:00'),
  (20, 'Xie', 'Xia', 'F', '1998-02-20', '13932661355', '267 Mochou Rd, Xuanwu District, Nanjing', 'O-', 'Urban-Rural Resident', '2020-05-13 10:00:00'),
  (21, 'Xiao', 'Lei', 'M', '1980-07-24', '18696298882', '230 Longpan Rd, Xuanwu District, Nanjing', 'A+', 'Urban-Rural Resident', '2019-09-23 14:00:00'),
  (22, 'Peng', 'Yue', 'F', '1949-03-16', '15143817155', '395 Jiqing Rd, Liuhe District, Nanjing', 'O+', 'Urban Employee', '2018-09-04 08:30:00'),
  (23, 'Xu', 'Xia', 'F', '1979-12-24', '18635256700', '101 Jiqing Rd, Jianye District, Nanjing', 'O+', 'Urban Employee', '2023-12-29 09:45:00'),
  (24, 'Tang', 'Li', 'F', '1974-03-03', '13922357606', '377 Ninghai Rd, Liuhe District, Nanjing', 'O+', 'Urban-Rural Resident', '2024-04-03 14:00:00'),
  (25, 'Jiang', 'Fei', 'M', '1994-12-02', '15127236265', '40 Hanzhong Rd, Jiangning District, Nanjing', 'A-', 'Urban Employee', '2024-02-28 13:45:00'),
  (26, 'Feng', 'Zhen', 'M', '1943-07-28', '19987171262', '140 Longpan Rd, Pukou District, Nanjing', 'B+', 'Urban-Rural Resident', '2023-05-10 12:30:00'),
  (27, 'Zhang', 'Chao', 'M', '1962-06-19', '19996638701', '53 Mochou Rd, Jianye District, Nanjing', 'AB+', 'Urban Employee', '2025-09-23 11:15:00'),
  (28, 'Ma', 'Wenjing', 'F', '1997-12-25', '18636848238', '319 Beijing W Rd, Qixia District, Nanjing', 'O+', 'Urban Employee', '2020-06-25 16:00:00'),
  (29, 'Fu', 'Ming', 'M', '1954-09-28', '13929708005', '31 Taiping Rd, Pukou District, Nanjing', 'O+', 'Urban Employee', '2018-02-03 08:45:00'),
  (30, 'Zhao', 'Xia', 'F', '1995-05-30', '13868254105', '126 Longpan Rd, Jiangning District, Nanjing', 'B+', 'Commercial', '2025-04-30 16:00:00'),
  (31, 'Cai', 'Jie', 'M', '1950-07-15', '18639192613', '393 Shuanglong Ave, Lishui District, Nanjing', 'O+', 'Urban-Rural Resident', '2022-05-30 10:45:00'),
  (32, 'Sun', 'Hong', 'F', '1999-07-21', '15125638633', '391 Hanzhong Rd, Yuhuatai District, Nanjing', 'O-', 'Urban-Rural Resident', '2019-01-24 13:15:00'),
  (33, 'Yang', 'Lin', 'F', '1961-05-03', '18794073313', '120 Zhongshan Rd, Lishui District, Nanjing', 'A-', 'Commercial', '2024-04-05 09:30:00'),
  (34, 'Chen', 'Kai', 'M', '1990-03-07', '18091669031', '233 Jiqing Rd, Lishui District, Nanjing', 'O-', 'Urban Employee', '2025-11-05 13:30:00'),
  (35, 'Shen', 'Juan', 'F', '1954-08-18', '18704861542', '331 Zhongshan Rd, Jiangning District, Nanjing', 'B+', 'Urban Employee', '2018-02-07 08:45:00'),
  (36, 'Han', 'Zhiwei', 'M', '2016-06-03', '18019520072', '180 Xianlin Ave, Gaochun District, Nanjing', 'O+', 'Urban-Rural Resident', '2021-10-10 12:45:00'),
  (37, 'Liang', 'Jing', 'F', '1944-11-18', '15253806235', '342 Shuanglong Ave, Gulou District, Nanjing', 'A+', 'Urban Employee', '2021-11-09 16:00:00'),
  (38, 'Luo', 'Bin', 'M', '2001-06-05', '15141422220', '18 Taiping Rd, Jianye District, Nanjing', 'B+', 'Urban-Rural Resident', '2022-08-30 09:30:00'),
  (39, 'Xie', 'Qiang', 'M', '1969-03-28', '13983067786', '196 Ningliu Rd, Yuhuatai District, Nanjing', 'O+', 'Commercial', '2022-12-28 16:45:00'),
  (40, 'Xu', 'Yan', 'F', '2013-07-02', '13871373744', '81 Jiqing Rd, Lishui District, Nanjing', 'O+', 'Urban Employee', '2019-04-27 09:45:00'),
  (41, 'Hu', 'Wenbo', 'M', '1950-03-11', '13811540908', '247 Hongwu Rd, Gaochun District, Nanjing', 'O-', 'Urban Employee', '2025-04-21 12:30:00'),
  (42, 'Zhao', 'Wei', 'M', '1994-06-25', '15186397177', '361 Jiangdong Rd, Gulou District, Nanjing', 'AB+', 'Commercial', '2025-04-21 16:30:00'),
  (43, 'He', 'Lin', 'F', '2006-09-21', '13816686329', '152 Jiangdong Rd, Jiangning District, Nanjing', 'O+', 'Urban Employee', '2020-02-02 11:30:00'),
  (44, 'Lin', 'Hao', 'M', '2012-10-29', '18070657557', '337 Taiping Rd, Yuhuatai District, Nanjing', 'B+', 'Urban Employee', '2026-01-07 10:00:00'),
  (45, 'Cai', 'Lin', 'F', '1962-04-12', '18770510821', '111 Jiqing Rd, Pukou District, Nanjing', 'A-', 'Commercial', '2019-12-07 09:00:00'),
  (46, 'Yang', 'Fei', 'M', '2001-09-11', '13967049571', '163 Ninghai Rd, Qixia District, Nanjing', 'B+', 'Urban-Rural Resident', '2020-08-29 13:30:00'),
  (47, 'Hu', 'Lin', 'F', '1955-10-04', '13869726503', '131 Longpan Rd, Yuhuatai District, Nanjing', 'O-', 'Urban-Rural Resident', '2026-05-18 10:00:00'),
  (48, 'Wu', 'Ming', 'M', '1971-11-24', '13846492642', '34 Ningliu Rd, Liuhe District, Nanjing', 'A+', 'Commercial', '2019-09-20 11:30:00'),
  (49, 'Li', 'Long', 'M', '1965-07-26', '15234447009', '153 Beijing W Rd, Gulou District, Nanjing', 'O+', 'Urban Employee', '2020-12-01 08:45:00'),
  (50, 'Jiang', 'Zihan', 'M', '2004-06-18', '15206027703', '98 Zhujiang Rd, Qinhuai District, Nanjing', 'B+', 'Urban Employee', '2021-02-25 12:15:00'),
  (51, 'Song', 'Ming', 'M', '2015-06-30', '18669360551', '187 Jiangdong Rd, Lishui District, Nanjing', 'A-', 'Self-pay', '2020-11-09 16:45:00'),
  (52, 'Sun', 'Haoran', 'M', '1946-11-04', '18601889465', '333 Zhujiang Rd, Xuanwu District, Nanjing', 'O+', 'Urban Employee', '2019-04-21 15:15:00'),
  (53, 'Gao', 'Lin', 'F', '1991-02-27', '15217767254', '302 Ninghai Rd, Qixia District, Nanjing', 'O-', 'Urban Employee', '2025-10-15 09:15:00'),
  (54, 'Cheng', 'Xiang', 'M', '1940-02-06', '17715181203', '349 Mochou Rd, Gulou District, Nanjing', 'AB+', 'Urban Employee', '2025-01-31 16:45:00'),
  (55, 'Wu', 'Zihan', 'M', '2009-12-23', '18091499912', '330 Zhujiang Rd, Jiangning District, Nanjing', 'O+', 'Self-pay', '2022-05-21 09:45:00'),
  (56, 'Hu', 'Tao', 'M', '1993-02-28', '19962742059', '218 Ningliu Rd, Xuanwu District, Nanjing', 'A+', 'Urban Employee', '2022-05-11 13:30:00'),
  (57, 'Cai', 'Yan', 'F', '1964-07-02', '13874183843', '372 Shuanglong Ave, Jianye District, Nanjing', 'O+', 'Urban Employee', '2024-04-22 14:00:00'),
  (58, 'Sun', 'Li', 'F', '1941-08-10', '18790892793', '94 Mochou Rd, Jianye District, Nanjing', 'B+', 'Urban Employee', '2018-07-20 16:15:00'),
  (59, 'Luo', 'Ying', 'F', '1977-10-23', '15232300859', '267 Ningliu Rd, Gaochun District, Nanjing', 'B+', 'Urban Employee', '2020-11-06 08:30:00'),
  (60, 'Li', 'Wenbo', 'M', '1985-12-27', '15112237384', '289 Ningliu Rd, Yuhuatai District, Nanjing', 'B+', 'Urban-Rural Resident', '2025-01-06 14:15:00'),
  (61, 'Yang', 'Qian', 'F', '1944-03-01', '15143595393', '41 Hanzhong Rd, Liuhe District, Nanjing', 'A+', 'Urban Employee', '2023-04-19 14:15:00'),
  (62, 'Cao', 'Mei', 'F', '1999-07-17', '13850502121', '296 Jiqing Rd, Qixia District, Nanjing', 'A+', 'Urban-Rural Resident', '2024-02-03 10:00:00'),
  (63, 'Guo', 'Min', 'F', '2017-10-27', '18707600806', '349 Hexi Ave, Yuhuatai District, Nanjing', 'A-', 'Commercial', '2020-02-05 08:45:00'),
  (64, 'Fu', 'Tianyu', 'M', '2020-01-15', '15125987790', '157 Ninghai Rd, Liuhe District, Nanjing', 'A+', 'Urban-Rural Resident', '2025-05-31 08:15:00'),
  (65, 'Shen', 'Xiaoyu', 'F', '1968-12-27', '15859602882', '5 Hexi Ave, Liuhe District, Nanjing', 'O-', 'Urban-Rural Resident', '2023-10-04 14:00:00'),
  (66, 'Dong', 'Ming', 'M', '1982-05-26', '18027045547', '105 Mochou Rd, Qinhuai District, Nanjing', 'AB+', 'Urban Employee', '2018-05-25 08:15:00'),
  (67, 'Lu', 'Yan', 'F', '2017-09-01', '18675784598', '16 Zhongshan Rd, Pukou District, Nanjing', 'A+', 'Self-pay', '2021-10-29 09:30:00'),
  (68, 'Peng', 'Qiang', 'M', '2002-12-09', '18680895184', '36 Jiangdong Rd, Gulou District, Nanjing', 'O+', 'Urban-Rural Resident', '2018-03-25 16:15:00'),
  (69, 'Deng', 'Peng', 'M', '2007-10-16', '18059581489', '68 Mochou Rd, Qixia District, Nanjing', 'B+', 'Urban Employee', '2020-09-26 16:30:00'),
  (70, 'Cai', 'Xue', 'F', '2001-02-17', '17733985231', '289 Beijing W Rd, Xuanwu District, Nanjing', 'A+', 'Urban-Rural Resident', '2023-10-31 16:30:00'),
  (71, 'Xiao', 'Jianguo', 'M', '1956-05-27', '15222261124', '47 Jiqing Rd, Gulou District, Nanjing', 'A+', 'Commercial', '2019-11-21 13:45:00'),
  (72, 'Ma', 'Meiling', 'F', '1978-01-03', '18001057894', '362 Zhujiang Rd, Gaochun District, Nanjing', 'A+', 'Urban-Rural Resident', '2021-06-27 15:00:00'),
  (73, 'Huang', 'Junjie', 'M', '1945-11-05', '13830208973', '267 Jiqing Rd, Liuhe District, Nanjing', 'AB+', 'Urban-Rural Resident', '2019-02-28 14:00:00'),
  (74, 'Yang', 'Yong', 'M', '1958-11-01', '15190447274', '66 Mochou Rd, Qixia District, Nanjing', 'O-', 'Self-pay', '2022-02-16 14:45:00'),
  (75, 'Han', 'Yaqi', 'F', '2018-10-29', '15136482527', '45 Hongwu Rd, Pukou District, Nanjing', 'O+', 'Urban-Rural Resident', '2021-04-02 16:45:00'),
  (76, 'Zhu', 'Xiaoyu', 'F', '1987-01-05', '18637746950', '218 Shuanglong Ave, Jianye District, Nanjing', 'A+', 'Urban Employee', '2025-02-24 08:45:00'),
  (77, 'Cao', 'Kai', 'M', '2004-12-09', '18765833500', '20 Hanzhong Rd, Xuanwu District, Nanjing', 'O-', 'Urban Employee', '2019-02-02 13:00:00'),
  (78, 'Luo', 'Min', 'F', '2014-07-22', '18741565087', '350 Shuanglong Ave, Liuhe District, Nanjing', 'O+', 'Self-pay', '2026-05-05 14:30:00'),
  (79, 'Yang', 'Meiling', 'F', '2022-03-02', '18766014033', '97 Jiqing Rd, Yuhuatai District, Nanjing', 'B+', 'Urban-Rural Resident', '2021-03-22 11:00:00'),
  (80, 'Xu', 'Dan', 'F', '2019-11-04', '15806399027', '248 Ninghai Rd, Gulou District, Nanjing', 'A+', 'Urban-Rural Resident', '2025-12-17 11:30:00'),
  (81, 'Ma', 'Yaqi', 'F', '1993-02-09', '15213974973', '178 Xianlin Ave, Qinhuai District, Nanjing', 'A+', 'Urban Employee', '2020-09-11 11:00:00'),
  (82, 'Yu', 'Hao', 'M', '1953-01-16', '15181478614', '48 Hanzhong Rd, Qinhuai District, Nanjing', 'A+', 'Urban Employee', '2021-11-05 14:00:00'),
  (83, 'Zhu', 'Lin', 'F', '1944-05-10', '13929899523', '224 Ninghai Rd, Gulou District, Nanjing', 'O+', 'Commercial', '2018-03-11 11:30:00'),
  (84, 'Deng', 'Jianguo', 'M', '1950-12-27', '19914547674', '299 Jiangdong Rd, Gaochun District, Nanjing', 'A+', 'Urban-Rural Resident', '2023-02-28 12:30:00'),
  (85, 'Wu', 'Ting', 'F', '1976-06-05', '13966575830', '245 Xianlin Ave, Xuanwu District, Nanjing', 'B+', 'Urban Employee', '2020-10-19 16:15:00'),
  (86, 'Xu', 'Hong', 'F', '2006-02-20', '13858722990', '43 Jiqing Rd, Yuhuatai District, Nanjing', 'A+', 'Urban Employee', '2025-07-21 10:45:00'),
  (87, 'Lin', 'Peng', 'M', '1960-08-13', '18733415763', '237 Hongwu Rd, Jianye District, Nanjing', 'O-', 'Self-pay', '2022-04-27 15:15:00'),
  (88, 'Wu', 'Peng', 'M', '2011-11-26', '13892236288', '319 Taiping Rd, Gulou District, Nanjing', 'O+', 'Urban-Rural Resident', '2022-05-29 14:15:00'),
  (89, 'He', 'Wenbo', 'M', '1952-03-12', '15881588159', '38 Zhujiang Rd, Qixia District, Nanjing', 'O+', 'Urban-Rural Resident', '2019-10-14 09:30:00'),
  (90, 'Lin', 'Lin', 'F', '1950-02-01', '15299583495', '251 Xianlin Ave, Qinhuai District, Nanjing', 'O-', 'Urban-Rural Resident', '2024-05-10 09:45:00'),
  (91, 'Ma', 'Junjie', 'M', '2019-11-04', '18677122112', '143 Mochou Rd, Yuhuatai District, Nanjing', 'A+', 'Urban-Rural Resident', '2023-11-08 09:00:00'),
  (92, 'Liu', 'Tao', 'M', '1965-11-22', '13907149582', '287 Zhujiang Rd, Liuhe District, Nanjing', 'B+', 'Urban-Rural Resident', '2018-06-21 08:30:00'),
  (93, 'Guo', 'Yaqi', 'F', '1991-11-28', '18010500704', '90 Beijing W Rd, Pukou District, Nanjing', 'A+', 'Urban Employee', '2022-07-12 15:30:00'),
  (94, 'Yang', 'Qiang', 'M', '1988-10-27', '18092747345', '371 Xianlin Ave, Lishui District, Nanjing', 'AB+', 'Commercial', '2019-12-20 13:15:00'),
  (95, 'Zhang', 'Wenjing', 'F', '1999-11-05', '18040306101', '228 Hanzhong Rd, Xuanwu District, Nanjing', 'A-', 'Urban-Rural Resident', '2018-12-14 14:00:00'),
  (96, 'Tang', 'Chao', 'M', '1971-09-15', '18650708766', '225 Zhongshan Rd, Liuhe District, Nanjing', 'B+', 'Urban-Rural Resident', '2020-12-11 10:30:00'),
  (97, 'Xu', 'Hui', 'M', '1990-03-02', '18008429963', '44 Hongwu Rd, Qixia District, Nanjing', 'O-', 'Urban-Rural Resident', '2024-04-18 14:15:00'),
  (98, 'Liu', 'Yan', 'F', '1979-12-19', '18021083418', '276 Beijing W Rd, Gaochun District, Nanjing', 'A+', 'Self-pay', '2018-01-02 15:30:00'),
  (99, 'Zhang', 'Zhiwei', 'M', '2016-05-03', '18686349466', '236 Longpan Rd, Jianye District, Nanjing', 'O+', 'Urban Employee', '2018-12-22 11:00:00'),
  (100, 'Peng', 'Haoran', 'M', '1941-11-06', '18659161897', '340 Hongwu Rd, Qinhuai District, Nanjing', 'A-', 'Urban Employee', '2022-06-13 12:00:00'),
  (101, 'Yu', 'Shan', 'F', '1967-11-18', '19961887647', '366 Beijing W Rd, Xuanwu District, Nanjing', 'A+', 'Urban Employee', '2018-06-11 10:45:00'),
  (102, 'Tang', 'Yu', 'M', '1966-02-04', '13907186569', '17 Hanzhong Rd, Lishui District, Nanjing', 'B+', 'Urban-Rural Resident', '2019-04-05 11:00:00'),
  (103, 'He', 'Ting', 'F', '1960-03-02', '13838081168', '345 Jiangdong Rd, Qinhuai District, Nanjing', 'A+', 'Urban Employee', '2023-04-08 12:00:00'),
  (104, 'Gao', 'Wei', 'M', '1987-01-30', '15112313162', '397 Jiangdong Rd, Liuhe District, Nanjing', 'B+', 'Urban Employee', '2025-03-23 08:15:00'),
  (105, 'Dong', 'Yuxuan', 'F', '1964-08-12', '15211780529', '149 Longpan Rd, Qinhuai District, Nanjing', 'O-', 'Urban Employee', '2019-02-15 11:30:00'),
  (106, 'Luo', 'Jie', 'M', '1941-04-18', '17737195785', '352 Beijing W Rd, Pukou District, Nanjing', 'A-', 'Urban-Rural Resident', '2021-12-17 09:30:00'),
  (107, 'Zhu', 'Gang', 'M', '2021-07-11', '18701384237', '256 Jiangdong Rd, Yuhuatai District, Nanjing', 'O-', 'Urban-Rural Resident', '2023-03-19 12:45:00'),
  (108, 'Zhou', 'Kai', 'M', '1979-08-17', '19978751837', '112 Xianlin Ave, Jianye District, Nanjing', 'A+', 'Urban Employee', '2018-07-09 12:45:00'),
  (109, 'Ma', 'Kai', 'M', '2009-02-25', '18744831483', '52 Ningliu Rd, Jianye District, Nanjing', 'A+', 'Commercial', '2020-10-22 14:00:00'),
  (110, 'Cao', 'Ying', 'F', '1963-12-03', '18690383323', '178 Taiping Rd, Lishui District, Nanjing', 'A-', 'Self-pay', '2023-08-19 15:30:00'),
  (111, 'Zhu', 'Tao', 'M', '2019-09-14', '18681276372', '216 Mochou Rd, Jianye District, Nanjing', 'B+', 'Urban Employee', '2023-08-28 09:30:00'),
  (112, 'Deng', 'Lin', 'F', '1953-08-20', '15840085860', '100 Beijing W Rd, Gaochun District, Nanjing', 'B+', 'Urban Employee', '2022-03-15 13:15:00'),
  (113, 'Xiao', 'Xia', 'F', '1981-11-13', '18063880430', '79 Shuanglong Ave, Yuhuatai District, Nanjing', 'O-', 'Urban-Rural Resident', '2022-11-05 16:45:00'),
  (114, 'Chen', 'Qiang', 'M', '1941-01-04', '19918816244', '297 Hongwu Rd, Xuanwu District, Nanjing', 'AB+', 'Urban Employee', '2024-04-28 13:45:00'),
  (115, 'Song', 'Yichen', 'M', '1968-06-25', '18737774439', '29 Jiangdong Rd, Jiangning District, Nanjing', 'O+', 'Urban Employee', '2024-10-13 10:15:00'),
  (116, 'Ma', 'Jianguo', 'M', '1958-05-19', '17733635643', '363 Taiping Rd, Qixia District, Nanjing', 'A+', 'Urban-Rural Resident', '2026-04-24 10:30:00'),
  (117, 'Sun', 'Zhiwei', 'M', '2000-03-10', '15111374082', '364 Mochou Rd, Gaochun District, Nanjing', 'O+', 'Urban-Rural Resident', '2019-08-17 12:45:00'),
  (118, 'Lin', 'Ruoxi', 'F', '1959-05-26', '18002372984', '340 Zhongshan Rd, Pukou District, Nanjing', 'O+', 'Urban Employee', '2018-04-02 12:30:00'),
  (119, 'Sun', 'Jing', 'F', '2015-03-24', '15835861805', '228 Taiping Rd, Gaochun District, Nanjing', 'O+', 'Urban Employee', '2024-08-06 14:45:00'),
  (120, 'Sun', 'Yan', 'F', '1969-11-19', '18093326400', '213 Jiqing Rd, Jianye District, Nanjing', 'O+', 'Urban-Rural Resident', '2023-12-24 14:45:00'),
  (121, 'Huang', 'Xinyi', 'F', '1950-09-17', '15855787341', '105 Hongwu Rd, Qinhuai District, Nanjing', 'B+', 'Urban-Rural Resident', '2025-11-02 09:30:00'),
  (122, 'Xiao', 'Yuxuan', 'F', '1975-12-16', '13800859071', '307 Xianlin Ave, Xuanwu District, Nanjing', 'A-', 'Urban Employee', '2023-03-06 08:00:00'),
  (123, 'Xu', 'Xiaoyu', 'F', '2020-12-23', '18678319777', '191 Zhujiang Rd, Qixia District, Nanjing', 'A-', 'Urban Employee', '2026-05-05 10:15:00'),
  (124, 'Xie', 'Yichen', 'M', '1954-12-15', '13862685368', '366 Taiping Rd, Lishui District, Nanjing', 'O+', 'Commercial', '2022-12-09 15:00:00'),
  (125, 'Liu', 'Juan', 'F', '1963-01-08', '18693039622', '216 Zhujiang Rd, Qinhuai District, Nanjing', 'O-', 'Urban-Rural Resident', '2019-08-05 16:30:00'),
  (126, 'Wang', 'Wenjing', 'F', '1942-01-05', '13880204673', '350 Shuanglong Ave, Qixia District, Nanjing', 'B+', 'Urban-Rural Resident', '2024-08-07 16:15:00'),
  (127, 'Zhou', 'Jie', 'M', '2017-05-12', '15127622909', '50 Ninghai Rd, Gulou District, Nanjing', 'O+', 'Urban Employee', '2021-02-01 15:15:00'),
  (128, 'Peng', 'Chao', 'M', '1957-11-01', '13994065169', '367 Mochou Rd, Liuhe District, Nanjing', 'AB+', 'Urban Employee', '2021-03-16 14:15:00'),
  (129, 'Huang', 'Jing', 'F', '2011-03-20', '19986732977', '315 Beijing W Rd, Gulou District, Nanjing', 'A+', 'Urban Employee', '2020-02-05 10:30:00'),
  (130, 'Huang', 'Xiaoyu', 'F', '1968-08-05', '18072862908', '36 Longpan Rd, Qinhuai District, Nanjing', 'A-', 'Urban Employee', '2022-08-28 09:15:00'),
  (131, 'Xu', 'Peng', 'M', '2002-11-10', '18618026154', '351 Longpan Rd, Lishui District, Nanjing', 'B+', 'Urban Employee', '2023-11-01 13:15:00'),
  (132, 'Dong', 'Wei', 'M', '1964-10-07', '18008698172', '346 Jiqing Rd, Liuhe District, Nanjing', 'O+', 'Urban Employee', '2022-06-27 14:15:00'),
  (133, 'Yuan', 'Zihan', 'M', '1948-02-19', '13955496214', '389 Xianlin Ave, Jiangning District, Nanjing', 'O+', 'Urban-Rural Resident', '2025-06-29 10:15:00'),
  (134, 'Lu', 'Shuang', 'F', '1950-05-16', '15225070481', '158 Jiangdong Rd, Liuhe District, Nanjing', 'AB+', 'Urban Employee', '2018-10-17 16:45:00'),
  (135, 'Sun', 'Xinyi', 'F', '1993-08-27', '17798587731', '287 Ninghai Rd, Lishui District, Nanjing', 'AB+', 'Urban Employee', '2025-03-14 09:30:00'),
  (136, 'Jiang', 'Yan', 'F', '2011-05-08', '15153683396', '111 Shuanglong Ave, Gaochun District, Nanjing', 'A+', 'Urban-Rural Resident', '2025-08-01 12:30:00'),
  (137, 'Ma', 'Yong', 'M', '1949-01-29', '18730414528', '378 Taiping Rd, Lishui District, Nanjing', 'O+', 'Urban Employee', '2022-05-28 16:15:00'),
  (138, 'Yu', 'Long', 'M', '1940-11-10', '19996537351', '77 Taiping Rd, Lishui District, Nanjing', 'O+', 'Commercial', '2018-04-04 14:45:00'),
  (139, 'Song', 'Ning', 'F', '1999-08-16', '19977675630', '83 Hexi Ave, Liuhe District, Nanjing', 'A-', 'Urban Employee', '2019-04-05 10:00:00'),
  (140, 'Yu', 'Tao', 'M', '2009-11-05', '18769204321', '21 Longpan Rd, Lishui District, Nanjing', 'O+', 'Urban Employee', '2024-02-07 08:30:00'),
  (141, 'Han', 'Xiang', 'M', '1999-12-18', '15896207723', '325 Zhongshan Rd, Xuanwu District, Nanjing', 'O+', 'Urban-Rural Resident', '2021-03-29 14:00:00'),
  (142, 'Zhu', 'Jianguo', 'M', '1995-02-22', '18023403820', '30 Ninghai Rd, Pukou District, Nanjing', 'A+', 'Urban Employee', '2026-07-31 14:00:00'),
  (143, 'Tang', 'Gang', 'M', '1984-01-26', '19958084103', '278 Beijing W Rd, Jianye District, Nanjing', 'A+', 'Urban Employee', '2020-12-31 09:30:00'),
  (144, 'Chen', 'Xiaoyu', 'F', '1993-12-08', '18009339973', '343 Taiping Rd, Lishui District, Nanjing', 'O+', 'Urban Employee', '2023-04-01 14:30:00'),
  (145, 'Song', 'Xue', 'F', '1990-05-17', '18008709693', '300 Hongwu Rd, Qinhuai District, Nanjing', 'A-', 'Urban Employee', '2026-03-03 09:45:00'),
  (146, 'Xie', 'Lin', 'F', '1983-09-29', '13968634429', '199 Hanzhong Rd, Qinhuai District, Nanjing', 'AB+', 'Urban Employee', '2021-05-17 13:30:00'),
  (147, 'Ma', 'Xiaoyu', 'F', '1974-07-14', '17779649495', '220 Jiqing Rd, Pukou District, Nanjing', 'O+', 'Urban Employee', '2025-05-20 12:00:00'),
  (148, 'Feng', 'Na', 'F', '1949-08-03', '19969889238', '135 Xianlin Ave, Qinhuai District, Nanjing', 'O-', 'Urban Employee', '2022-06-29 08:00:00'),
  (149, 'Wu', 'Kai', 'M', '1981-03-05', '18617253973', '40 Mochou Rd, Qixia District, Nanjing', 'A+', 'Urban Employee', '2025-12-28 14:45:00'),
  (150, 'Sun', 'Xue', 'F', '1985-09-21', '18053024263', '182 Longpan Rd, Qixia District, Nanjing', 'O-', 'Urban-Rural Resident', '2021-12-05 16:30:00'),
  (151, 'Jiang', 'Wenbo', 'M', '1941-10-18', '15840646865', '169 Jiqing Rd, Qixia District, Nanjing', 'O+', 'Urban Employee', '2025-11-15 11:15:00'),
  (152, 'He', 'Jianguo', 'M', '2008-09-24', '15203729378', '271 Longpan Rd, Pukou District, Nanjing', 'A+', 'Urban Employee', '2020-10-09 11:45:00'),
  (153, 'Guo', 'Xiang', 'M', '1974-08-19', '18046985203', '40 Hongwu Rd, Qinhuai District, Nanjing', 'A+', 'Urban-Rural Resident', '2025-03-08 15:15:00'),
  (154, 'Cheng', 'Yaqi', 'F', '1953-08-13', '13886707379', '117 Taiping Rd, Gaochun District, Nanjing', 'O-', 'Urban Employee', '2023-12-30 15:30:00'),
  (155, 'Wang', 'Jianguo', 'M', '1988-03-04', '19999287528', '207 Beijing W Rd, Jianye District, Nanjing', 'O+', 'Urban-Rural Resident', '2025-10-25 08:15:00'),
  (156, 'Cai', 'Yue', 'F', '1978-03-31', '18755986892', '26 Taiping Rd, Qinhuai District, Nanjing', 'B+', 'Urban-Rural Resident', '2021-06-02 08:30:00'),
  (157, 'Lu', 'Dan', 'F', '1990-03-16', '18650979619', '282 Hexi Ave, Yuhuatai District, Nanjing', 'O-', 'Urban Employee', '2019-10-07 09:45:00'),
  (158, 'Fu', 'Hong', 'F', '1988-04-19', '13884787488', '158 Hanzhong Rd, Gulou District, Nanjing', 'A+', 'Urban Employee', '2021-08-29 10:15:00'),
  (159, 'Yuan', 'Lin', 'F', '2018-03-02', '13917668140', '155 Mochou Rd, Liuhe District, Nanjing', 'A+', 'Urban-Rural Resident', '2022-10-23 12:45:00'),
  (160, 'Xie', 'Fang', 'F', '2001-01-04', '18094300915', '397 Ningliu Rd, Pukou District, Nanjing', 'O+', 'Urban-Rural Resident', '2021-11-22 11:00:00'),
  (161, 'Yuan', 'Yu', 'M', '1988-11-07', '13994493827', '129 Beijing W Rd, Gaochun District, Nanjing', 'O+', 'Self-pay', '2025-01-14 10:00:00'),
  (162, 'Luo', 'Qiang', 'M', '1965-12-06', '13839155519', '146 Mochou Rd, Qinhuai District, Nanjing', 'A+', 'Urban Employee', '2024-03-30 11:15:00'),
  (163, 'Fu', 'Gang', 'M', '1973-01-22', '17730215410', '228 Ningliu Rd, Gulou District, Nanjing', 'A+', 'Urban-Rural Resident', '2021-07-10 10:15:00'),
  (164, 'Deng', 'Jie', 'M', '2013-02-16', '13856159267', '144 Taiping Rd, Jianye District, Nanjing', 'AB+', 'Urban-Rural Resident', '2018-02-10 09:30:00'),
  (165, 'Xu', 'Ying', 'F', '1994-07-22', '13835607943', '338 Longpan Rd, Qixia District, Nanjing', 'O+', 'Urban Employee', '2021-07-05 08:00:00'),
  (166, 'Deng', 'Peng', 'M', '2011-01-28', '13922235486', '12 Hongwu Rd, Qinhuai District, Nanjing', 'AB+', 'Self-pay', '2019-04-09 15:45:00'),
  (167, 'Hu', 'Yan', 'F', '1958-10-19', '15897432821', '340 Hexi Ave, Pukou District, Nanjing', 'A-', 'Commercial', '2022-07-22 08:15:00'),
  (168, 'Peng', 'Yu', 'M', '1990-01-20', '18737683119', '362 Hexi Ave, Jianye District, Nanjing', 'A-', 'Urban-Rural Resident', '2019-05-30 10:45:00'),
  (169, 'Cheng', 'Kai', 'M', '2016-01-06', '17770164091', '83 Zhongshan Rd, Lishui District, Nanjing', 'B+', 'Commercial', '2024-03-06 16:30:00'),
  (170, 'Liu', 'Tianyu', 'M', '1970-02-08', '18098816784', '41 Hongwu Rd, Jianye District, Nanjing', 'B+', 'Urban-Rural Resident', '2020-05-26 12:45:00'),
  (171, 'Tang', 'Kai', 'M', '2019-11-17', '17760159016', '102 Taiping Rd, Jiangning District, Nanjing', 'A-', 'Urban Employee', '2023-06-14 13:00:00'),
  (172, 'Luo', 'Qian', 'F', '1980-10-14', '15255692207', '75 Ningliu Rd, Pukou District, Nanjing', 'O-', 'Urban Employee', '2025-07-28 15:00:00'),
  (173, 'Gao', 'Yichen', 'M', '1998-02-28', '18602965210', '31 Beijing W Rd, Xuanwu District, Nanjing', 'O-', 'Urban Employee', '2020-10-29 15:00:00'),
  (174, 'Guo', 'Jun', 'M', '2020-04-21', '15132599515', '368 Mochou Rd, Qinhuai District, Nanjing', 'B+', 'Urban-Rural Resident', '2018-11-12 09:45:00'),
  (175, 'Yu', 'Zhen', 'M', '1997-12-14', '18609545393', '376 Zhongshan Rd, Gulou District, Nanjing', 'A+', 'Urban Employee', '2020-12-27 10:45:00'),
  (176, 'Xiao', 'Ting', 'F', '1942-03-07', '18672012819', '283 Jiangdong Rd, Yuhuatai District, Nanjing', 'O+', 'Urban Employee', '2018-02-11 08:45:00'),
  (177, 'Jiang', 'Peng', 'M', '1983-10-30', '19961342047', '349 Xianlin Ave, Gulou District, Nanjing', 'B+', 'Urban Employee', '2025-02-10 13:00:00'),
  (178, 'Peng', 'Lei', 'M', '2005-04-14', '19932523671', '215 Ninghai Rd, Jianye District, Nanjing', 'A+', 'Urban Employee', '2025-04-17 12:45:00'),
  (179, 'Xiao', 'Qian', 'F', '2020-03-09', '15873579996', '384 Longpan Rd, Lishui District, Nanjing', 'O-', 'Urban-Rural Resident', '2021-11-12 13:45:00'),
  (180, 'Zhang', 'Long', 'M', '1975-11-05', '18694046314', '333 Ninghai Rd, Qinhuai District, Nanjing', 'B+', 'Urban Employee', '2023-08-22 09:45:00'),
  (181, 'Zhou', 'Min', 'F', '1962-07-14', '15223639877', '178 Ninghai Rd, Liuhe District, Nanjing', 'B+', 'Urban Employee', '2026-04-22 13:45:00'),
  (182, 'Hu', 'Yichen', 'M', '1950-06-24', '13870417309', '37 Hanzhong Rd, Jianye District, Nanjing', 'O+', 'Urban Employee', '2026-06-08 09:00:00'),
  (183, 'Jiang', 'Kai', 'M', '1954-08-08', '15282079972', '22 Taiping Rd, Jiangning District, Nanjing', 'B+', 'Urban Employee', '2024-03-06 14:45:00'),
  (184, 'Cai', 'Yaqi', 'F', '1993-07-19', '15209440548', '223 Zhongshan Rd, Gulou District, Nanjing', 'B+', 'Self-pay', '2025-01-04 11:00:00'),
  (185, 'He', 'Ning', 'F', '2009-03-22', '18690934408', '322 Zhongshan Rd, Liuhe District, Nanjing', 'B+', 'Urban Employee', '2025-02-09 12:00:00'),
  (186, 'Deng', 'Haoran', 'M', '1979-12-10', '13910661960', '292 Zhujiang Rd, Jianye District, Nanjing', 'A+', 'Urban Employee', '2022-07-24 14:45:00'),
  (187, 'Dong', 'Na', 'F', '1961-06-06', '19959485898', '191 Hongwu Rd, Gaochun District, Nanjing', 'A+', 'Commercial', '2024-03-02 11:45:00'),
  (188, 'Shen', 'Zihan', 'M', '2005-06-05', '19978792109', '314 Beijing W Rd, Pukou District, Nanjing', 'O-', 'Urban Employee', '2022-03-22 12:15:00'),
  (189, 'Xie', 'Jing', 'F', '2003-03-10', '15207756698', '214 Jiqing Rd, Qinhuai District, Nanjing', 'O+', 'Urban Employee', '2018-08-20 08:30:00'),
  (190, 'Sun', 'Li', 'F', '1954-07-15', '18092261116', '331 Jiangdong Rd, Qinhuai District, Nanjing', 'AB+', 'Urban Employee', '2021-02-17 14:45:00'),
  (191, 'Liang', 'Ming', 'M', '2021-06-24', '18782359246', '90 Shuanglong Ave, Gulou District, Nanjing', 'B+', 'Urban Employee', '2021-08-18 15:45:00'),
  (192, 'Zhang', 'Lan', 'F', '2018-10-15', '15229131712', '104 Zhongshan Rd, Jiangning District, Nanjing', 'A+', 'Urban-Rural Resident', '2020-09-18 16:30:00'),
  (193, 'Yuan', 'Hao', 'M', '1989-08-17', '13873765647', '182 Beijing W Rd, Xuanwu District, Nanjing', 'O+', 'Urban-Rural Resident', '2024-03-23 09:45:00'),
  (194, 'Liang', 'Jun', 'M', '1976-02-16', '13897943073', '267 Mochou Rd, Lishui District, Nanjing', 'A-', 'Urban Employee', '2023-02-09 08:00:00'),
  (195, 'Wu', 'Wei', 'M', '2010-09-24', '15187216358', '319 Taiping Rd, Qixia District, Nanjing', 'A+', 'Urban-Rural Resident', '2024-02-03 10:00:00'),
  (196, 'Yang', 'Yuxuan', 'F', '1962-01-10', '17728807931', '279 Ningliu Rd, Gaochun District, Nanjing', 'B+', 'Urban Employee', '2024-08-24 12:00:00'),
  (197, 'Li', 'Zhen', 'M', '1945-10-18', '18038400134', '256 Hongwu Rd, Lishui District, Nanjing', 'O-', 'Urban Employee', '2022-11-23 11:00:00'),
  (198, 'Ma', 'Haoran', 'M', '1962-12-12', '17756537596', '398 Zhujiang Rd, Xuanwu District, Nanjing', 'O+', 'Urban Employee', '2024-01-14 13:15:00'),
  (199, 'He', 'Bin', 'M', '1963-03-25', '15878535274', '141 Hexi Ave, Gulou District, Nanjing', 'A+', 'Commercial', '2023-02-08 15:45:00'),
  (200, 'Cai', 'Meiling', 'F', '1972-03-21', '15105137268', '385 Jiangdong Rd, Jiangning District, Nanjing', 'AB+', 'Urban-Rural Resident', '2025-05-01 13:00:00');

-- appointments (200 rows: 120 Completed, 18 Cancelled, 12 No-show, 50 Scheduled)
INSERT INTO appointments (appointment_id, patient_id, doctor_id, appointment_date, appointment_time, status, reason, created_at) VALUES
  (1, 120, 120, '2026-09-03', '15:00:00', 'Completed', 'Routine check-up', '2026-08-20 16:58:00'),
  (2, 102, 120, '2026-09-04', '11:20:00', 'Completed', 'Medication review', '2026-08-22 10:26:00'),
  (3, 43, 117, '2026-09-03', '16:00:00', 'Completed', 'Referral from community clinic', '2026-08-22 14:50:00'),
  (4, 92, 87, '2026-09-04', '08:20:00', 'Completed', 'Persistent pain', '2026-08-22 16:26:00'),
  (5, 43, 110, '2026-09-02', '09:40:00', 'Cancelled', 'Test results review', '2026-08-23 10:09:00'),
  (6, 93, 48, '2026-09-03', '08:40:00', 'Cancelled', 'Follow-up visit', '2026-08-23 11:05:00'),
  (7, 187, 55, '2026-09-04', '16:40:00', 'Completed', 'Follow-up visit', '2026-08-24 10:29:00'),
  (8, 180, 9, '2026-09-03', '09:00:00', 'Completed', 'Post-operative review', '2026-08-28 09:46:00'),
  (9, 78, 29, '2026-09-08', '08:40:00', 'Completed', 'Persistent pain', '2026-08-28 17:53:00'),
  (10, 169, 6, '2026-09-10', '10:20:00', 'Completed', 'Referral from community clinic', '2026-08-30 09:57:00'),
  (11, 62, 78, '2026-09-10', '14:00:00', 'Completed', 'Medication review', '2026-08-30 18:22:00'),
  (12, 103, 78, '2026-09-09', '11:20:00', 'Cancelled', 'Follow-up visit', '2026-09-01 19:51:00'),
  (13, 132, 112, '2026-09-10', '11:00:00', 'Completed', 'New symptoms', '2026-09-01 21:13:00'),
  (14, 42, 48, '2026-09-15', '11:40:00', 'Completed', 'Routine check-up', '2026-09-03 13:09:00'),
  (15, 193, 76, '2026-09-15', '09:20:00', 'Completed', 'Post-operative review', '2026-09-03 15:45:00'),
  (16, 185, 52, '2026-09-10', '11:20:00', 'Completed', 'Post-operative review', '2026-09-03 19:02:00'),
  (17, 102, 112, '2026-09-18', '10:00:00', 'Completed', 'Post-operative review', '2026-09-04 15:21:00'),
  (18, 23, 77, '2026-09-10', '08:20:00', 'Completed', 'New symptoms', '2026-09-05 08:39:00'),
  (19, 37, 59, '2026-09-12', '14:20:00', 'Completed', 'Follow-up visit', '2026-09-05 14:38:00'),
  (20, 8, 46, '2026-09-21', '15:40:00', 'Completed', 'Test results review', '2026-09-08 17:01:00'),
  (21, 93, 120, '2026-09-17', '11:00:00', 'Completed', 'Test results review', '2026-09-08 18:51:00'),
  (22, 151, 103, '2026-09-12', '16:20:00', 'No-show', 'New symptoms', '2026-09-09 18:08:00'),
  (23, 27, 25, '2026-09-14', '09:20:00', 'Completed', 'Referral from community clinic', '2026-09-10 18:37:00'),
  (24, 156, 113, '2026-09-19', '10:20:00', 'Completed', 'Persistent pain', '2026-09-11 20:36:00'),
  (25, 119, 35, '2026-09-16', '15:00:00', 'Completed', 'Persistent pain', '2026-09-12 15:35:00'),
  (26, 74, 119, '2026-09-14', '16:40:00', 'No-show', 'Persistent pain', '2026-09-13 08:08:00'),
  (27, 28, 29, '2026-09-23', '15:00:00', 'Cancelled', 'New symptoms', '2026-09-13 21:06:00'),
  (28, 174, 86, '2026-09-24', '10:20:00', 'Cancelled', 'Routine check-up', '2026-09-14 12:07:00'),
  (29, 175, 74, '2026-10-01', '09:40:00', 'Completed', 'Follow-up visit', '2026-09-18 13:53:00'),
  (30, 31, 51, '2026-09-26', '08:40:00', 'Completed', 'Persistent pain', '2026-09-19 10:08:00'),
  (31, 64, 50, '2026-10-06', '15:20:00', 'Completed', 'Routine check-up', '2026-09-22 10:08:00'),
  (32, 191, 34, '2026-09-24', '10:40:00', 'Completed', 'Referral from community clinic', '2026-09-22 10:16:00'),
  (33, 83, 9, '2026-09-28', '16:40:00', 'Cancelled', 'Post-operative review', '2026-09-22 17:05:00'),
  (34, 193, 6, '2026-09-24', '10:40:00', 'Cancelled', 'Referral from community clinic', '2026-09-23 12:41:00'),
  (35, 19, 80, '2026-09-29', '10:00:00', 'Completed', 'Routine check-up', '2026-09-23 13:52:00'),
  (36, 175, 60, '2026-09-28', '14:20:00', 'Completed', 'New symptoms', '2026-09-25 10:59:00'),
  (37, 26, 112, '2026-09-29', '09:40:00', 'Completed', 'Persistent pain', '2026-09-26 15:45:00'),
  (38, 20, 97, '2026-10-06', '11:40:00', 'No-show', 'Persistent pain', '2026-09-27 20:17:00'),
  (39, 64, 69, '2026-10-03', '16:00:00', 'Cancelled', 'New symptoms', '2026-09-28 19:27:00'),
  (40, 71, 66, '2026-10-03', '16:40:00', 'Completed', 'Medication review', '2026-09-29 12:34:00'),
  (41, 199, 56, '2026-10-02', '14:00:00', 'Completed', 'Follow-up visit', '2026-09-29 15:20:00'),
  (42, 17, 60, '2026-10-06', '09:00:00', 'Cancelled', 'Persistent pain', '2026-09-30 19:05:00'),
  (43, 48, 98, '2026-10-07', '08:20:00', 'Completed', 'Routine check-up', '2026-10-01 13:23:00'),
  (44, 95, 57, '2026-10-15', '15:00:00', 'Completed', 'Post-operative review', '2026-10-02 08:11:00'),
  (45, 127, 24, '2026-10-12', '08:40:00', 'Completed', 'Follow-up visit', '2026-10-02 08:43:00'),
  (46, 38, 99, '2026-10-13', '10:40:00', 'Completed', 'New symptoms', '2026-10-03 13:14:00'),
  (47, 107, 55, '2026-10-16', '14:40:00', 'Completed', 'New symptoms', '2026-10-03 13:43:00'),
  (48, 33, 40, '2026-10-16', '08:20:00', 'Completed', 'Referral from community clinic', '2026-10-04 10:10:00'),
  (49, 108, 27, '2026-10-09', '11:20:00', 'Completed', 'Referral from community clinic', '2026-10-04 12:36:00'),
  (50, 116, 64, '2026-10-08', '15:20:00', 'Completed', 'Follow-up visit', '2026-10-04 17:33:00'),
  (51, 177, 20, '2026-10-17', '09:20:00', 'Completed', 'Test results review', '2026-10-04 19:18:00'),
  (52, 33, 28, '2026-10-13', '08:00:00', 'Completed', 'Persistent pain', '2026-10-04 21:22:00'),
  (53, 26, 26, '2026-10-15', '16:40:00', 'Completed', 'Follow-up visit', '2026-10-05 12:29:00'),
  (54, 38, 88, '2026-10-20', '08:40:00', 'Completed', 'Persistent pain', '2026-10-06 13:07:00'),
  (55, 92, 91, '2026-10-15', '10:20:00', 'Completed', 'Test results review', '2026-10-06 14:36:00'),
  (56, 196, 22, '2026-10-16', '08:20:00', 'No-show', 'Post-operative review', '2026-10-06 18:47:00'),
  (57, 124, 83, '2026-10-19', '16:20:00', 'Completed', 'New symptoms', '2026-10-06 21:02:00'),
  (58, 106, 2, '2026-10-21', '16:20:00', 'Completed', 'Test results review', '2026-10-07 14:37:00'),
  (59, 143, 75, '2026-10-19', '14:20:00', 'Completed', 'Medication review', '2026-10-07 17:22:00'),
  (60, 117, 25, '2026-10-19', '16:40:00', 'No-show', 'Persistent pain', '2026-10-08 10:39:00'),
  (61, 84, 13, '2026-10-17', '15:00:00', 'Completed', 'New symptoms', '2026-10-08 20:19:00'),
  (62, 42, 33, '2026-10-12', '10:00:00', 'Cancelled', 'Referral from community clinic', '2026-10-08 20:53:00'),
  (63, 61, 90, '2026-10-22', '16:00:00', 'Completed', 'Persistent pain', '2026-10-09 21:05:00'),
  (64, 168, 37, '2026-10-15', '16:00:00', 'Completed', 'Test results review', '2026-10-09 21:55:00'),
  (65, 132, 52, '2026-10-12', '15:40:00', 'Completed', 'Persistent pain', '2026-10-11 17:02:00'),
  (66, 69, 2, '2026-10-21', '11:40:00', 'Completed', 'Post-operative review', '2026-10-11 18:26:00'),
  (67, 192, 44, '2026-10-17', '11:40:00', 'Completed', 'Medication review', '2026-10-12 13:31:00'),
  (68, 33, 104, '2026-10-24', '08:40:00', 'Cancelled', 'Medication review', '2026-10-13 18:27:00'),
  (69, 158, 26, '2026-10-21', '09:40:00', 'Completed', 'Test results review', '2026-10-15 12:13:00'),
  (70, 154, 72, '2026-10-28', '08:20:00', 'Completed', 'Referral from community clinic', '2026-10-15 13:29:00'),
  (71, 120, 19, '2026-10-20', '14:00:00', 'Completed', 'Medication review', '2026-10-15 16:45:00'),
  (72, 109, 77, '2026-10-22', '15:00:00', 'Completed', 'New symptoms', '2026-10-16 10:05:00'),
  (73, 127, 16, '2026-10-30', '08:20:00', 'Cancelled', 'New symptoms', '2026-10-16 15:31:00'),
  (74, 174, 98, '2026-10-19', '09:20:00', 'Completed', 'Persistent pain', '2026-10-18 17:42:00'),
  (75, 73, 10, '2026-10-20', '08:40:00', 'Completed', 'Referral from community clinic', '2026-10-19 13:59:00'),
  (76, 75, 80, '2026-10-23', '10:00:00', 'Completed', 'Persistent pain', '2026-10-20 09:16:00'),
  (77, 192, 45, '2026-10-22', '16:20:00', 'Cancelled', 'Routine check-up', '2026-10-20 19:31:00'),
  (78, 53, 110, '2026-10-21', '16:40:00', 'Completed', 'New symptoms', '2026-10-20 20:05:00'),
  (79, 86, 77, '2026-11-02', '16:00:00', 'Completed', 'Referral from community clinic', '2026-10-20 21:37:00'),
  (80, 124, 65, '2026-10-29', '15:00:00', 'Completed', 'Post-operative review', '2026-10-21 12:04:00'),
  (81, 5, 9, '2026-10-28', '14:20:00', 'Completed', 'Medication review', '2026-10-21 19:33:00'),
  (82, 141, 51, '2026-11-02', '08:40:00', 'Completed', 'Medication review', '2026-10-21 20:21:00'),
  (83, 193, 83, '2026-10-30', '16:40:00', 'Completed', 'Post-operative review', '2026-10-23 17:23:00'),
  (84, 39, 38, '2026-10-28', '11:00:00', 'Completed', 'Follow-up visit', '2026-10-23 17:25:00'),
  (85, 67, 37, '2026-10-31', '08:00:00', 'Completed', 'Follow-up visit', '2026-10-24 10:39:00'),
  (86, 64, 75, '2026-11-06', '10:00:00', 'No-show', 'Persistent pain', '2026-10-24 20:04:00'),
  (87, 194, 65, '2026-10-29', '14:40:00', 'Completed', 'Routine check-up', '2026-10-24 20:13:00'),
  (88, 101, 52, '2026-11-04', '09:00:00', 'Completed', 'Referral from community clinic', '2026-10-24 20:30:00'),
  (89, 138, 65, '2026-11-05', '14:20:00', 'Completed', 'Referral from community clinic', '2026-10-25 11:29:00'),
  (90, 187, 87, '2026-10-27', '14:40:00', 'Completed', 'Post-operative review', '2026-10-26 08:49:00'),
  (91, 6, 77, '2026-11-04', '14:40:00', 'Cancelled', 'Routine check-up', '2026-10-26 19:15:00'),
  (92, 199, 120, '2026-10-30', '11:00:00', 'Completed', 'Follow-up visit', '2026-10-28 08:56:00'),
  (93, 102, 70, '2026-11-03', '15:20:00', 'Completed', 'Follow-up visit', '2026-10-29 09:37:00'),
  (94, 151, 76, '2026-11-10', '14:40:00', 'Completed', 'Referral from community clinic', '2026-10-29 16:39:00'),
  (95, 184, 59, '2026-10-30', '08:40:00', 'Cancelled', 'Post-operative review', '2026-10-29 17:07:00'),
  (96, 92, 39, '2026-11-02', '09:00:00', 'Completed', 'Post-operative review', '2026-10-30 18:54:00'),
  (97, 33, 67, '2026-11-07', '14:20:00', 'No-show', 'Post-operative review', '2026-11-02 18:51:00'),
  (98, 123, 78, '2026-11-04', '16:40:00', 'Completed', 'New symptoms', '2026-11-03 15:28:00'),
  (99, 189, 62, '2026-11-16', '14:20:00', 'Completed', 'Medication review', '2026-11-04 08:17:00'),
  (100, 153, 45, '2026-11-14', '16:20:00', 'Completed', 'Routine check-up', '2026-11-04 14:44:00'),
  (101, 78, 43, '2026-11-09', '10:00:00', 'Completed', 'Routine check-up', '2026-11-04 15:53:00'),
  (102, 122, 44, '2026-11-16', '15:40:00', 'Completed', 'Post-operative review', '2026-11-05 09:24:00'),
  (103, 94, 33, '2026-11-07', '09:40:00', 'Completed', 'Follow-up visit', '2026-11-05 11:21:00'),
  (104, 27, 82, '2026-11-14', '09:00:00', 'Completed', 'Post-operative review', '2026-11-05 13:01:00'),
  (105, 56, 80, '2026-11-17', '09:20:00', 'Completed', 'Post-operative review', '2026-11-09 18:31:00'),
  (106, 109, 99, '2026-11-24', '09:20:00', 'Completed', 'Routine check-up', '2026-11-10 09:34:00'),
  (107, 32, 81, '2026-11-18', '08:20:00', 'Completed', 'Referral from community clinic', '2026-11-10 19:15:00'),
  (108, 88, 85, '2026-11-16', '08:00:00', 'Completed', 'New symptoms', '2026-11-10 19:51:00'),
  (109, 66, 66, '2026-11-25', '14:00:00', 'No-show', 'Referral from community clinic', '2026-11-11 20:16:00'),
  (110, 144, 70, '2026-11-20', '15:40:00', 'Completed', 'Medication review', '2026-11-13 18:55:00'),
  (111, 77, 116, '2026-11-17', '16:20:00', 'Completed', 'Persistent pain', '2026-11-14 16:44:00'),
  (112, 103, 45, '2026-11-23', '08:40:00', 'Completed', 'Follow-up visit', '2026-11-14 18:42:00'),
  (113, 21, 53, '2026-11-25', '16:20:00', 'Completed', 'Test results review', '2026-11-15 08:01:00'),
  (114, 35, 85, '2026-11-28', '16:00:00', 'Completed', 'Post-operative review', '2026-11-15 11:26:00'),
  (115, 8, 61, '2026-11-28', '09:00:00', 'Completed', 'Routine check-up', '2026-11-15 16:36:00'),
  (116, 74, 10, '2026-11-20', '10:00:00', 'Completed', 'Post-operative review', '2026-11-15 16:44:00'),
  (117, 35, 117, '2026-11-26', '15:40:00', 'Completed', 'Medication review', '2026-11-15 16:54:00'),
  (118, 172, 98, '2026-11-30', '09:40:00', 'Completed', 'Referral from community clinic', '2026-11-16 17:02:00'),
  (119, 34, 59, '2026-11-27', '11:20:00', 'No-show', 'Persistent pain', '2026-11-17 12:42:00'),
  (120, 82, 79, '2026-11-23', '14:20:00', 'Cancelled', 'New symptoms', '2026-11-17 15:59:00'),
  (121, 13, 102, '2026-11-27', '10:00:00', 'Completed', 'New symptoms', '2026-11-19 09:15:00'),
  (122, 154, 93, '2026-12-01', '14:40:00', 'Completed', 'Routine check-up', '2026-11-20 14:40:00'),
  (123, 180, 61, '2026-12-01', '09:40:00', 'Completed', 'Referral from community clinic', '2026-11-20 16:21:00'),
  (124, 153, 47, '2026-11-30', '14:40:00', 'Cancelled', 'Medication review', '2026-11-21 09:31:00'),
  (125, 88, 49, '2026-12-01', '11:00:00', 'Completed', 'Referral from community clinic', '2026-11-21 13:38:00'),
  (126, 16, 80, '2026-12-07', '15:20:00', 'Completed', 'Test results review', '2026-11-23 14:32:00'),
  (127, 70, 92, '2026-11-28', '10:00:00', 'No-show', 'Medication review', '2026-11-23 16:12:00'),
  (128, 132, 60, '2026-12-05', '15:00:00', 'Completed', 'Follow-up visit', '2026-11-23 18:58:00'),
  (129, 2, 45, '2026-11-25', '11:20:00', 'Completed', 'Follow-up visit', '2026-11-24 13:43:00'),
  (130, 142, 57, '2026-12-08', '08:40:00', 'Completed', 'Medication review', '2026-11-24 20:10:00'),
  (131, 185, 83, '2026-12-05', '10:40:00', 'No-show', 'Post-operative review', '2026-11-26 10:30:00'),
  (132, 171, 47, '2026-12-09', '08:00:00', 'Completed', 'Medication review', '2026-11-26 10:42:00'),
  (133, 57, 105, '2026-12-11', '10:40:00', 'Completed', 'Routine check-up', '2026-11-27 10:51:00'),
  (134, 185, 65, '2026-12-10', '16:20:00', 'No-show', 'Test results review', '2026-11-27 18:05:00'),
  (135, 184, 109, '2026-12-05', '11:40:00', 'Completed', 'Medication review', '2026-11-27 20:01:00'),
  (136, 104, 97, '2026-12-03', '09:40:00', 'Completed', 'New symptoms', '2026-11-27 20:45:00'),
  (137, 179, 7, '2026-12-01', '16:20:00', 'Completed', 'Routine check-up', '2026-11-28 16:35:00'),
  (138, 109, 31, '2026-12-03', '11:20:00', 'Completed', 'Follow-up visit', '2026-11-28 16:48:00'),
  (139, 51, 3, '2026-12-04', '16:00:00', 'Completed', 'Test results review', '2026-11-28 17:48:00'),
  (140, 71, 96, '2026-12-07', '15:00:00', 'Completed', 'Test results review', '2026-11-29 09:24:00'),
  (141, 62, 54, '2026-12-12', '09:20:00', 'Completed', 'Routine check-up', '2026-11-29 10:05:00'),
  (142, 62, 42, '2026-12-01', '16:40:00', 'Completed', 'Routine check-up', '2026-11-29 16:40:00'),
  (143, 78, 13, '2026-12-01', '14:40:00', 'Completed', 'Follow-up visit', '2026-11-30 11:41:00'),
  (144, 67, 39, '2026-12-08', '10:20:00', 'Completed', 'Routine check-up', '2026-11-30 21:52:00'),
  (145, 70, 57, '2026-12-03', '16:20:00', 'Completed', 'Test results review', '2026-12-01 10:16:00'),
  (146, 39, 118, '2026-12-02', '08:20:00', 'Completed', 'Follow-up visit', '2026-12-01 11:33:00'),
  (147, 41, 43, '2026-12-08', '11:20:00', 'Completed', 'Medication review', '2026-12-02 13:03:00'),
  (148, 199, 110, '2026-12-09', '11:20:00', 'Completed', 'Persistent pain', '2026-12-02 16:48:00'),
  (149, 97, 64, '2026-12-07', '11:00:00', 'Completed', 'Test results review', '2026-12-03 10:24:00'),
  (150, 76, 64, '2026-12-16', '15:40:00', 'Scheduled', 'Routine check-up', '2026-12-04 11:17:00'),
  (151, 82, 111, '2026-12-18', '08:40:00', 'Scheduled', 'Persistent pain', '2026-12-04 12:32:00'),
  (152, 108, 44, '2026-12-18', '08:00:00', 'Scheduled', 'Medication review', '2026-12-04 20:20:00'),
  (153, 147, 34, '2026-12-17', '11:20:00', 'Scheduled', 'New symptoms', '2026-12-06 15:25:00'),
  (154, 128, 58, '2026-12-11', '08:40:00', 'Cancelled', 'New symptoms', '2026-12-09 08:07:00'),
  (155, 111, 59, '2026-12-21', '08:40:00', 'Scheduled', 'Post-operative review', '2026-12-10 14:25:00'),
  (156, 118, 27, '2026-12-22', '16:20:00', 'Scheduled', 'Medication review', '2026-12-10 21:05:00'),
  (157, 153, 83, '2026-12-24', '14:20:00', 'Scheduled', 'Follow-up visit', '2026-12-11 18:23:00'),
  (158, 110, 1, '2026-12-15', '11:00:00', 'Scheduled', 'Post-operative review', '2026-12-11 18:31:00'),
  (159, 17, 96, '2026-12-15', '15:00:00', 'Scheduled', 'Medication review', '2026-12-11 18:49:00'),
  (160, 183, 39, '2026-12-16', '16:20:00', 'Scheduled', 'Referral from community clinic', '2026-12-11 19:25:00'),
  (161, 189, 97, '2026-12-21', '11:40:00', 'Scheduled', 'Post-operative review', '2026-12-13 08:58:00'),
  (162, 48, 99, '2026-12-23', '09:20:00', 'Scheduled', 'Post-operative review', '2026-12-13 16:16:00'),
  (163, 156, 10, '2026-12-22', '09:40:00', 'Scheduled', 'Post-operative review', '2026-12-14 09:40:00'),
  (164, 96, 13, '2026-12-15', '16:40:00', 'Scheduled', 'New symptoms', '2026-12-14 11:11:00'),
  (165, 85, 42, '2026-12-21', '14:40:00', 'Scheduled', 'Persistent pain', '2026-12-15 15:22:00'),
  (166, 166, 42, '2026-12-18', '10:00:00', 'Scheduled', 'Persistent pain', '2026-12-17 18:25:00'),
  (167, 130, 106, '2026-12-21', '14:00:00', 'Scheduled', 'Follow-up visit', '2026-12-18 17:42:00'),
  (168, 159, 2, '2026-12-31', '10:20:00', 'Scheduled', 'Follow-up visit', '2026-12-19 11:26:00'),
  (169, 9, 70, '2027-01-01', '16:40:00', 'Scheduled', 'Persistent pain', '2026-12-19 15:36:00'),
  (170, 13, 85, '2026-12-30', '08:20:00', 'Scheduled', 'New symptoms', '2026-12-19 21:09:00'),
  (171, 8, 44, '2026-12-29', '09:40:00', 'Scheduled', 'New symptoms', '2026-12-22 13:12:00'),
  (172, 99, 25, '2026-12-30', '16:20:00', 'Scheduled', 'Post-operative review', '2026-12-23 10:06:00'),
  (173, 46, 23, '2026-12-31', '10:00:00', 'Scheduled', 'Referral from community clinic', '2026-12-23 13:24:00'),
  (174, 60, 68, '2027-01-05', '15:40:00', 'Scheduled', 'Routine check-up', '2026-12-23 13:38:00'),
  (175, 46, 62, '2027-01-08', '08:20:00', 'Scheduled', 'Test results review', '2026-12-25 15:17:00'),
  (176, 153, 93, '2026-12-28', '16:00:00', 'Scheduled', 'Test results review', '2026-12-25 19:27:00'),
  (177, 104, 48, '2027-01-08', '09:20:00', 'Scheduled', 'Routine check-up', '2026-12-26 13:55:00'),
  (178, 196, 53, '2027-01-02', '16:40:00', 'Scheduled', 'Medication review', '2026-12-26 15:53:00'),
  (179, 5, 27, '2026-12-28', '15:00:00', 'Scheduled', 'New symptoms', '2026-12-26 19:21:00'),
  (180, 100, 89, '2027-01-07', '10:00:00', 'Scheduled', 'Routine check-up', '2026-12-27 10:28:00'),
  (181, 187, 41, '2026-12-28', '09:00:00', 'Scheduled', 'Test results review', '2026-12-27 11:51:00'),
  (182, 170, 61, '2026-12-31', '15:00:00', 'Scheduled', 'Referral from community clinic', '2026-12-27 16:34:00'),
  (183, 14, 22, '2026-12-30', '11:20:00', 'Scheduled', 'Persistent pain', '2026-12-29 09:21:00'),
  (184, 104, 16, '2027-01-02', '16:00:00', 'Scheduled', 'New symptoms', '2026-12-29 10:19:00'),
  (185, 107, 98, '2027-01-05', '14:00:00', 'Scheduled', 'Referral from community clinic', '2026-12-31 09:33:00'),
  (186, 2, 49, '2027-01-05', '16:20:00', 'Scheduled', 'Routine check-up', '2026-12-31 20:41:00'),
  (187, 23, 54, '2027-01-05', '14:40:00', 'Scheduled', 'Routine check-up', '2027-01-01 09:28:00'),
  (188, 181, 37, '2027-01-15', '15:00:00', 'Scheduled', 'Post-operative review', '2027-01-01 15:06:00'),
  (189, 69, 84, '2027-01-08', '10:00:00', 'Scheduled', 'Test results review', '2027-01-01 18:37:00'),
  (190, 47, 34, '2027-01-11', '08:20:00', 'Scheduled', 'Medication review', '2027-01-02 09:49:00'),
  (191, 130, 36, '2027-01-12', '15:40:00', 'Scheduled', 'Test results review', '2027-01-02 10:55:00'),
  (192, 169, 112, '2027-01-07', '15:00:00', 'Scheduled', 'Follow-up visit', '2027-01-02 17:38:00'),
  (193, 22, 33, '2027-01-08', '15:40:00', 'Scheduled', 'Post-operative review', '2027-01-03 19:51:00'),
  (194, 11, 33, '2027-01-13', '15:20:00', 'Scheduled', 'Post-operative review', '2027-01-04 15:14:00'),
  (195, 74, 19, '2027-01-11', '08:20:00', 'Scheduled', 'New symptoms', '2027-01-05 18:58:00'),
  (196, 117, 56, '2027-01-08', '16:00:00', 'Scheduled', 'Medication review', '2027-01-06 11:12:00'),
  (197, 180, 93, '2027-01-08', '14:40:00', 'Scheduled', 'Referral from community clinic', '2027-01-06 17:06:00'),
  (198, 46, 36, '2027-01-13', '16:40:00', 'Scheduled', 'Post-operative review', '2027-01-08 12:26:00'),
  (199, 166, 39, '2027-01-16', '16:40:00', 'Scheduled', 'Post-operative review', '2027-01-08 18:53:00'),
  (200, 143, 48, '2027-01-16', '11:00:00', 'Scheduled', 'Persistent pain', '2027-01-11 13:53:00');

-- medical_records (200 rows: 120 from completed appointments, 80 walk-in/emergency)
INSERT INTO medical_records (record_id, patient_id, doctor_id, appointment_id, visit_date, diagnosis, icd10_code, prescription) VALUES
  (1, 120, 120, 1, '2026-09-03', 'Functional dyspepsia', 'K30', 'Herbal granules twice daily'),
  (2, 43, 117, 3, '2026-09-03', 'Functional dyspepsia', 'K30', 'Herbal granules twice daily'),
  (3, 180, 9, 8, '2026-09-03', 'Cerebral infarction (follow-up)', 'I63.9', 'Aspirin 100 mg once daily'),
  (4, 12, 38, NULL, '2026-09-04', 'Cholelithiasis', 'K80.2', 'Elective cholecystectomy referral'),
  (5, 102, 120, 2, '2026-09-04', 'Functional dyspepsia', 'K30', 'Herbal granules twice daily'),
  (6, 92, 87, 4, '2026-09-04', 'Atopic dermatitis', 'L20.9', 'Hydrocortisone cream 1% twice daily'),
  (7, 187, 55, 7, '2026-09-04', 'Renal calculus', 'N20.0', 'Increased fluid intake; tamsulosin 0.2 mg'),
  (8, 167, 45, NULL, '2026-09-05', 'Knee osteoarthritis', 'M17.9', 'Glucosamine; physiotherapy'),
  (9, 168, 47, NULL, '2026-09-05', 'Lumbar disc herniation', 'M51.2', 'Physiotherapy; celecoxib 200 mg once daily'),
  (10, 54, 66, NULL, '2026-09-05', 'Polycystic ovary syndrome', 'E28.2', 'Lifestyle advice; review in 3 months'),
  (11, 158, 68, NULL, '2026-09-06', 'Acute upper respiratory infection', 'J06.9', 'Paracetamol syrup as needed'),
  (12, 22, 71, NULL, '2026-09-07', 'Acute gastroenteritis', 'A09', 'Oral rehydration salts'),
  (13, 24, 99, NULL, '2026-09-08', 'Acute gastroenteritis', 'A09', 'IV fluids; ondansetron 4 mg'),
  (14, 78, 29, 9, '2026-09-08', 'Type 2 diabetes mellitus', 'E11.9', 'Metformin 500 mg twice daily'),
  (15, 9, 99, NULL, '2026-09-09', 'Laceration of hand', 'S61.9', 'Wound suturing; tetanus booster'),
  (16, 46, 69, NULL, '2026-09-10', 'Acute gastroenteritis', 'A09', 'Oral rehydration salts'),
  (17, 14, 108, NULL, '2026-09-10', 'Lung cancer (chemotherapy cycle)', 'C34.9', 'Chemotherapy cycle as planned'),
  (18, 169, 6, 10, '2026-09-10', 'Stable angina pectoris', 'I20.8', 'Isosorbide mononitrate 20 mg twice daily'),
  (19, 62, 78, 11, '2026-09-10', 'Myopia', 'H52.1', 'Spectacle prescription updated'),
  (20, 132, 112, 13, '2026-09-10', 'Frozen shoulder', 'M75.0', 'Physiotherapy; home exercises'),
  (21, 185, 52, 16, '2026-09-10', 'Chronic subdural haematoma (follow-up)', 'S06.5', 'CT review in 4 weeks'),
  (22, 23, 77, 18, '2026-09-10', 'Myopia', 'H52.1', 'Spectacle prescription updated'),
  (23, 26, 102, NULL, '2026-09-11', 'Acute gastroenteritis', 'A09', 'IV fluids; ondansetron 4 mg'),
  (24, 99, 37, NULL, '2026-09-11', 'Acute appendicitis', 'K35.8', 'Laparoscopic appendectomy scheduled'),
  (25, 111, 45, NULL, '2026-09-11', 'Distal radius fracture', 'S52.5', 'Cast immobilisation for 6 weeks'),
  (26, 53, 71, NULL, '2026-09-11', 'Acute gastroenteritis', 'A09', 'Oral rehydration salts'),
  (27, 178, 72, NULL, '2026-09-12', 'Acute upper respiratory infection', 'J06.9', 'Paracetamol syrup as needed'),
  (28, 37, 59, 19, '2026-09-12', 'Benign prostatic hyperplasia', 'N40', 'Tamsulosin 0.2 mg once daily'),
  (29, 27, 25, 23, '2026-09-14', 'Type 2 diabetes mellitus', 'E11.9', 'Metformin 500 mg twice daily'),
  (30, 42, 48, 14, '2026-09-15', 'Distal radius fracture', 'S52.5', 'Cast immobilisation for 6 weeks'),
  (31, 193, 76, 15, '2026-09-15', 'Allergic conjunctivitis', 'H10.1', 'Olopatadine eye drops twice daily'),
  (32, 51, 68, NULL, '2026-09-16', 'Acute upper respiratory infection', 'J06.9', 'Paracetamol syrup as needed'),
  (33, 119, 35, 25, '2026-09-16', 'Chronic kidney disease stage 3', 'N18.3', 'Dietary advice; review in 3 months'),
  (34, 87, 44, NULL, '2026-09-17', 'Lumbar disc herniation', 'M51.2', 'Physiotherapy; celecoxib 200 mg once daily'),
  (35, 36, 47, NULL, '2026-09-17', 'Knee osteoarthritis', 'M17.9', 'Glucosamine; physiotherapy'),
  (36, 93, 120, 21, '2026-09-17', 'Chronic fatigue', 'R53', 'Herbal decoction for 2 weeks'),
  (37, 148, 40, NULL, '2026-09-18', 'Acute appendicitis', 'K35.8', 'Laparoscopic appendectomy scheduled'),
  (38, 102, 112, 17, '2026-09-18', 'Frozen shoulder', 'M75.0', 'Physiotherapy; home exercises'),
  (39, 156, 113, 24, '2026-09-19', 'Post-stroke rehabilitation', 'Z50.9', 'Physiotherapy three times weekly'),
  (40, 79, 86, NULL, '2026-09-20', 'Atopic dermatitis', 'L20.9', 'Hydrocortisone cream 1% twice daily'),
  (41, 153, 60, NULL, '2026-09-20', 'Renal calculus', 'N20.0', 'Increased fluid intake; tamsulosin 0.2 mg'),
  (42, 84, 19, NULL, '2026-09-21', 'Chronic gastritis', 'K29.5', 'Omeprazole 20 mg once daily'),
  (43, 8, 46, 20, '2026-09-21', 'Distal radius fracture', 'S52.5', 'Cast immobilisation for 6 weeks'),
  (44, 41, 17, NULL, '2026-09-23', 'Community-acquired pneumonia', 'J18.9', 'Amoxicillin-clavulanate 625 mg three times daily'),
  (45, 142, 16, NULL, '2026-09-24', 'Community-acquired pneumonia', 'J18.9', 'Amoxicillin-clavulanate 625 mg three times daily'),
  (46, 191, 34, 32, '2026-09-24', 'Chronic kidney disease stage 3', 'N18.3', 'Dietary advice; review in 3 months'),
  (47, 36, 90, NULL, '2026-09-25', 'Acne vulgaris', 'L70.0', 'Adapalene gel 0.1% at night'),
  (48, 31, 51, 30, '2026-09-26', 'Chronic subdural haematoma (follow-up)', 'S06.5', 'CT review in 4 weeks'),
  (49, 135, 27, NULL, '2026-09-27', 'Hypothyroidism', 'E03.9', 'Levothyroxine 50 mcg once daily'),
  (50, 66, 14, NULL, '2026-09-28', 'Community-acquired pneumonia', 'J18.9', 'Amoxicillin-clavulanate 625 mg three times daily'),
  (51, 64, 45, NULL, '2026-09-28', 'Knee osteoarthritis', 'M17.9', 'Glucosamine; physiotherapy'),
  (52, 175, 60, 36, '2026-09-28', 'Benign prostatic hyperplasia', 'N40', 'Tamsulosin 0.2 mg once daily'),
  (53, 19, 80, 35, '2026-09-29', 'Chronic tonsillitis', 'J35.0', 'Amoxicillin 500 mg three times daily'),
  (54, 26, 112, 37, '2026-09-29', 'Frozen shoulder', 'M75.0', 'Physiotherapy; home exercises'),
  (55, 1, 101, NULL, '2026-09-30', 'Laceration of hand', 'S61.9', 'Wound suturing; tetanus booster'),
  (56, 175, 74, 29, '2026-10-01', 'Age-related cataract', 'H25.9', 'Surgical referral'),
  (57, 199, 56, 41, '2026-10-02', 'Renal calculus', 'N20.0', 'Increased fluid intake; tamsulosin 0.2 mg'),
  (58, 71, 66, 40, '2026-10-03', 'Polycystic ovary syndrome', 'E28.2', 'Lifestyle advice; review in 3 months'),
  (59, 6, 46, NULL, '2026-10-05', 'Lumbar disc herniation', 'M51.2', 'Physiotherapy; celecoxib 200 mg once daily'),
  (60, 120, 14, NULL, '2026-10-06', 'Asthma', 'J45.9', 'Budesonide-formoterol inhaler twice daily'),
  (61, 64, 50, 31, '2026-10-06', 'Chronic subdural haematoma (follow-up)', 'S06.5', 'CT review in 4 weeks'),
  (62, 48, 98, 43, '2026-10-07', 'Laceration of hand', 'S61.9', 'Wound suturing; tetanus booster'),
  (63, 116, 64, 50, '2026-10-08', 'Routine antenatal check', 'Z34.9', 'Folic acid 0.4 mg once daily'),
  (64, 178, 71, NULL, '2026-10-09', 'Acute gastroenteritis', 'A09', 'Oral rehydration salts'),
  (65, 42, 17, NULL, '2026-10-09', 'Asthma', 'J45.9', 'Budesonide-formoterol inhaler twice daily'),
  (66, 108, 27, 49, '2026-10-09', 'Hyperlipidaemia', 'E78.5', 'Atorvastatin 20 mg at night'),
  (67, 99, 99, NULL, '2026-10-10', 'Laceration of hand', 'S61.9', 'Wound suturing; tetanus booster'),
  (68, 198, 8, NULL, '2026-10-10', 'Cerebral infarction (follow-up)', 'I63.9', 'Aspirin 100 mg once daily'),
  (69, 51, 120, NULL, '2026-10-10', 'Chronic fatigue', 'R53', 'Herbal decoction for 2 weeks'),
  (70, 133, 38, NULL, '2026-10-10', 'Inguinal hernia', 'K40.9', 'Elective hernia repair; analgesia'),
  (71, 21, 120, NULL, '2026-10-11', 'Functional dyspepsia', 'K30', 'Herbal granules twice daily'),
  (72, 127, 24, 45, '2026-10-12', 'Chronic gastritis', 'K29.5', 'Omeprazole 20 mg once daily'),
  (73, 132, 52, 65, '2026-10-12', 'Concussion', 'S06.0', 'Observation; paracetamol as needed'),
  (74, 38, 99, 46, '2026-10-13', 'Ankle sprain', 'S93.4', 'RICE advice; ibuprofen 400 mg'),
  (75, 33, 28, 52, '2026-10-13', 'Hyperlipidaemia', 'E78.5', 'Atorvastatin 20 mg at night'),
  (76, 128, 98, NULL, '2026-10-14', 'Laceration of hand', 'S61.9', 'Wound suturing; tetanus booster'),
  (77, 95, 57, 44, '2026-10-15', 'Benign prostatic hyperplasia', 'N40', 'Tamsulosin 0.2 mg once daily'),
  (78, 26, 26, 53, '2026-10-15', 'Hypothyroidism', 'E03.9', 'Levothyroxine 50 mcg once daily'),
  (79, 92, 91, 55, '2026-10-15', 'Chronic periodontitis', 'K05.3', 'Scaling and root planing'),
  (80, 168, 37, 64, '2026-10-15', 'Acute appendicitis', 'K35.8', 'Laparoscopic appendectomy scheduled'),
  (81, 27, 45, NULL, '2026-10-16', 'Distal radius fracture', 'S52.5', 'Cast immobilisation for 6 weeks'),
  (82, 107, 55, 47, '2026-10-16', 'Renal calculus', 'N20.0', 'Increased fluid intake; tamsulosin 0.2 mg'),
  (83, 33, 40, 48, '2026-10-16', 'Inguinal hernia', 'K40.9', 'Elective hernia repair; analgesia'),
  (84, 57, 16, NULL, '2026-10-17', 'Asthma', 'J45.9', 'Budesonide-formoterol inhaler twice daily'),
  (85, 177, 20, 51, '2026-10-17', 'Chronic gastritis', 'K29.5', 'Omeprazole 20 mg once daily'),
  (86, 84, 13, 61, '2026-10-17', 'Community-acquired pneumonia', 'J18.9', 'Amoxicillin-clavulanate 625 mg three times daily'),
  (87, 192, 44, 67, '2026-10-17', 'Distal radius fracture', 'S52.5', 'Cast immobilisation for 6 weeks'),
  (88, 104, 18, NULL, '2026-10-18', 'COPD exacerbation', 'J44.1', 'Tiotropium inhaler once daily'),
  (89, 124, 83, 57, '2026-10-19', 'Chronic tonsillitis', 'J35.0', 'Amoxicillin 500 mg three times daily'),
  (90, 143, 75, 59, '2026-10-19', 'Allergic conjunctivitis', 'H10.1', 'Olopatadine eye drops twice daily'),
  (91, 174, 98, 74, '2026-10-19', 'Laceration of hand', 'S61.9', 'Wound suturing; tetanus booster'),
  (92, 199, 18, NULL, '2026-10-20', 'Asthma', 'J45.9', 'Budesonide-formoterol inhaler twice daily'),
  (93, 38, 88, 54, '2026-10-20', 'Atopic dermatitis', 'L20.9', 'Hydrocortisone cream 1% twice daily'),
  (94, 120, 19, 71, '2026-10-20', 'Chronic gastritis', 'K29.5', 'Omeprazole 20 mg once daily'),
  (95, 73, 10, 75, '2026-10-20', 'Migraine without aura', 'G43.0', 'Ibuprofen 400 mg as needed'),
  (96, 162, 16, NULL, '2026-10-21', 'Asthma', 'J45.9', 'Budesonide-formoterol inhaler twice daily'),
  (97, 106, 2, 58, '2026-10-21', 'Chronic heart failure', 'I50.9', 'Furosemide 20 mg once daily'),
  (98, 69, 2, 66, '2026-10-21', 'Stable angina pectoris', 'I20.8', 'Isosorbide mononitrate 20 mg twice daily'),
  (99, 158, 26, 69, '2026-10-21', 'Type 2 diabetes mellitus', 'E11.9', 'Metformin 500 mg twice daily'),
  (100, 53, 110, 78, '2026-10-21', 'Post-stroke rehabilitation', 'Z50.9', 'Physiotherapy three times weekly'),
  (101, 118, 52, NULL, '2026-10-22', 'Chronic subdural haematoma (follow-up)', 'S06.5', 'CT review in 4 weeks'),
  (102, 200, 71, NULL, '2026-10-22', 'Acute upper respiratory infection', 'J06.9', 'Paracetamol syrup as needed'),
  (103, 61, 90, 63, '2026-10-22', 'Acne vulgaris', 'L70.0', 'Adapalene gel 0.1% at night'),
  (104, 109, 77, 72, '2026-10-22', 'Myopia', 'H52.1', 'Spectacle prescription updated'),
  (105, 75, 80, 76, '2026-10-23', 'Chronic tonsillitis', 'J35.0', 'Amoxicillin 500 mg three times daily'),
  (106, 170, 77, NULL, '2026-10-24', 'Myopia', 'H52.1', 'Spectacle prescription updated'),
  (107, 118, 87, NULL, '2026-10-25', 'Acne vulgaris', 'L70.0', 'Adapalene gel 0.1% at night'),
  (108, 164, 102, NULL, '2026-10-27', 'Acute gastroenteritis', 'A09', 'IV fluids; ondansetron 4 mg'),
  (109, 118, 72, NULL, '2026-10-27', 'Acute gastroenteritis', 'A09', 'Oral rehydration salts'),
  (110, 82, 43, NULL, '2026-10-27', 'Lumbar disc herniation', 'M51.2', 'Physiotherapy; celecoxib 200 mg once daily'),
  (111, 187, 87, 90, '2026-10-27', 'Atopic dermatitis', 'L20.9', 'Hydrocortisone cream 1% twice daily'),
  (112, 154, 72, 70, '2026-10-28', 'Acute gastroenteritis', 'A09', 'Oral rehydration salts'),
  (113, 5, 9, 81, '2026-10-28', 'Cerebral infarction (follow-up)', 'I63.9', 'Aspirin 100 mg once daily'),
  (114, 39, 38, 84, '2026-10-28', 'Acute appendicitis', 'K35.8', 'Laparoscopic appendectomy scheduled'),
  (115, 43, 74, NULL, '2026-10-29', 'Allergic conjunctivitis', 'H10.1', 'Olopatadine eye drops twice daily'),
  (116, 194, 67, NULL, '2026-10-29', 'Acute gastroenteritis', 'A09', 'Oral rehydration salts'),
  (117, 40, 45, NULL, '2026-10-29', 'Lumbar disc herniation', 'M51.2', 'Physiotherapy; celecoxib 200 mg once daily'),
  (118, 124, 65, 80, '2026-10-29', 'Polycystic ovary syndrome', 'E28.2', 'Lifestyle advice; review in 3 months'),
  (119, 194, 65, 87, '2026-10-29', 'Polycystic ovary syndrome', 'E28.2', 'Lifestyle advice; review in 3 months'),
  (120, 193, 83, 83, '2026-10-30', 'Allergic rhinitis', 'J30.4', 'Mometasone nasal spray once daily'),
  (121, 199, 120, 92, '2026-10-30', 'Functional dyspepsia', 'K30', 'Herbal granules twice daily'),
  (122, 67, 37, 85, '2026-10-31', 'Cholelithiasis', 'K80.2', 'Elective cholecystectomy referral'),
  (123, 123, 101, NULL, '2026-11-02', 'Laceration of hand', 'S61.9', 'Wound suturing; tetanus booster'),
  (124, 127, 71, NULL, '2026-11-02', 'Acute upper respiratory infection', 'J06.9', 'Paracetamol syrup as needed'),
  (125, 86, 77, 79, '2026-11-02', 'Allergic conjunctivitis', 'H10.1', 'Olopatadine eye drops twice daily'),
  (126, 141, 51, 82, '2026-11-02', 'Concussion', 'S06.0', 'Observation; paracetamol as needed'),
  (127, 92, 39, 96, '2026-11-02', 'Inguinal hernia', 'K40.9', 'Elective hernia repair; analgesia'),
  (128, 102, 70, 93, '2026-11-03', 'Acute gastroenteritis', 'A09', 'Oral rehydration salts'),
  (129, 101, 52, 88, '2026-11-04', 'Concussion', 'S06.0', 'Observation; paracetamol as needed'),
  (130, 123, 78, 98, '2026-11-04', 'Myopia', 'H52.1', 'Spectacle prescription updated'),
  (131, 47, 102, NULL, '2026-11-05', 'Laceration of hand', 'S61.9', 'Wound suturing; tetanus booster'),
  (132, 138, 65, 89, '2026-11-05', 'Routine antenatal check', 'Z34.9', 'Folic acid 0.4 mg once daily'),
  (133, 137, 43, NULL, '2026-11-06', 'Knee osteoarthritis', 'M17.9', 'Glucosamine; physiotherapy'),
  (134, 94, 33, 103, '2026-11-07', 'Urinary tract infection', 'N39.0', 'Nitrofurantoin 100 mg twice daily'),
  (135, 67, 97, NULL, '2026-11-08', 'Ankle sprain', 'S93.4', 'RICE advice; ibuprofen 400 mg'),
  (136, 85, 39, NULL, '2026-11-09', 'Acute appendicitis', 'K35.8', 'Laparoscopic appendectomy scheduled'),
  (137, 78, 43, 101, '2026-11-09', 'Distal radius fracture', 'S52.5', 'Cast immobilisation for 6 weeks'),
  (138, 151, 76, 94, '2026-11-10', 'Age-related cataract', 'H25.9', 'Surgical referral'),
  (139, 80, 13, NULL, '2026-11-12', 'COPD exacerbation', 'J44.1', 'Tiotropium inhaler once daily'),
  (140, 31, 44, NULL, '2026-11-13', 'Knee osteoarthritis', 'M17.9', 'Glucosamine; physiotherapy'),
  (141, 132, 101, NULL, '2026-11-14', 'Laceration of hand', 'S61.9', 'Wound suturing; tetanus booster'),
  (142, 153, 45, 100, '2026-11-14', 'Distal radius fracture', 'S52.5', 'Cast immobilisation for 6 weeks'),
  (143, 27, 82, 104, '2026-11-14', 'Allergic rhinitis', 'J30.4', 'Mometasone nasal spray once daily'),
  (144, 159, 68, NULL, '2026-11-15', 'Acute gastroenteritis', 'A09', 'Oral rehydration salts'),
  (145, 82, 18, NULL, '2026-11-15', 'Acute bronchitis', 'J20.9', 'Ambroxol 30 mg three times daily'),
  (146, 189, 62, 99, '2026-11-16', 'Polycystic ovary syndrome', 'E28.2', 'Lifestyle advice; review in 3 months'),
  (147, 122, 44, 102, '2026-11-16', 'Distal radius fracture', 'S52.5', 'Cast immobilisation for 6 weeks'),
  (148, 88, 85, 108, '2026-11-16', 'Acne vulgaris', 'L70.0', 'Adapalene gel 0.1% at night'),
  (149, 56, 80, 105, '2026-11-17', 'Chronic tonsillitis', 'J35.0', 'Amoxicillin 500 mg three times daily'),
  (150, 77, 116, 111, '2026-11-17', 'Functional dyspepsia', 'K30', 'Herbal granules twice daily'),
  (151, 181, 97, NULL, '2026-11-18', 'Laceration of hand', 'S61.9', 'Wound suturing; tetanus booster'),
  (152, 32, 81, 107, '2026-11-18', 'Chronic tonsillitis', 'J35.0', 'Amoxicillin 500 mg three times daily'),
  (153, 91, 102, NULL, '2026-11-20', 'Acute gastroenteritis', 'A09', 'IV fluids; ondansetron 4 mg'),
  (154, 65, 48, NULL, '2026-11-20', 'Lumbar disc herniation', 'M51.2', 'Physiotherapy; celecoxib 200 mg once daily'),
  (155, 144, 70, 110, '2026-11-20', 'Acute upper respiratory infection', 'J06.9', 'Paracetamol syrup as needed'),
  (156, 74, 10, 116, '2026-11-20', 'Cerebral infarction (follow-up)', 'I63.9', 'Aspirin 100 mg once daily'),
  (157, 47, 69, NULL, '2026-11-22', 'Acute gastroenteritis', 'A09', 'Oral rehydration salts'),
  (158, 175, 42, NULL, '2026-11-22', 'Acute appendicitis', 'K35.8', 'Laparoscopic appendectomy scheduled'),
  (159, 86, 45, NULL, '2026-11-23', 'Distal radius fracture', 'S52.5', 'Cast immobilisation for 6 weeks'),
  (160, 103, 45, 112, '2026-11-23', 'Distal radius fracture', 'S52.5', 'Cast immobilisation for 6 weeks'),
  (161, 109, 99, 106, '2026-11-24', 'Acute gastroenteritis', 'A09', 'IV fluids; ondansetron 4 mg'),
  (162, 148, 40, NULL, '2026-11-25', 'Cholelithiasis', 'K80.2', 'Elective cholecystectomy referral'),
  (163, 21, 53, 113, '2026-11-25', 'Chronic subdural haematoma (follow-up)', 'S06.5', 'CT review in 4 weeks'),
  (164, 2, 45, 129, '2026-11-25', 'Knee osteoarthritis', 'M17.9', 'Glucosamine; physiotherapy'),
  (165, 35, 117, 117, '2026-11-26', 'Chronic fatigue', 'R53', 'Herbal decoction for 2 weeks'),
  (166, 13, 102, 121, '2026-11-27', 'Laceration of hand', 'S61.9', 'Wound suturing; tetanus booster'),
  (167, 35, 85, 114, '2026-11-28', 'Acne vulgaris', 'L70.0', 'Adapalene gel 0.1% at night'),
  (168, 8, 61, 115, '2026-11-28', 'Polycystic ovary syndrome', 'E28.2', 'Lifestyle advice; review in 3 months'),
  (169, 172, 98, 118, '2026-11-30', 'Laceration of hand', 'S61.9', 'Wound suturing; tetanus booster'),
  (170, 175, 70, NULL, '2026-12-01', 'Acute gastroenteritis', 'A09', 'Oral rehydration salts'),
  (171, 154, 93, 122, '2026-12-01', 'Chronic periodontitis', 'K05.3', 'Scaling and root planing'),
  (172, 180, 61, 123, '2026-12-01', 'Routine antenatal check', 'Z34.9', 'Folic acid 0.4 mg once daily'),
  (173, 88, 49, 125, '2026-12-01', 'Chronic subdural haematoma (follow-up)', 'S06.5', 'CT review in 4 weeks'),
  (174, 179, 7, 137, '2026-12-01', 'Insomnia', 'G47.0', 'Sleep hygiene advice; zolpidem 5 mg at night'),
  (175, 62, 42, 142, '2026-12-01', 'Inguinal hernia', 'K40.9', 'Elective hernia repair; analgesia'),
  (176, 78, 13, 143, '2026-12-01', 'Asthma', 'J45.9', 'Budesonide-formoterol inhaler twice daily'),
  (177, 69, 41, NULL, '2026-12-02', 'Inguinal hernia', 'K40.9', 'Elective hernia repair; analgesia'),
  (178, 39, 118, 146, '2026-12-02', 'Functional dyspepsia', 'K30', 'Herbal granules twice daily'),
  (179, 5, 44, NULL, '2026-12-03', 'Distal radius fracture', 'S52.5', 'Cast immobilisation for 6 weeks'),
  (180, 104, 97, 136, '2026-12-03', 'Laceration of hand', 'S61.9', 'Wound suturing; tetanus booster'),
  (181, 109, 31, 138, '2026-12-03', 'Urinary tract infection', 'N39.0', 'Nitrofurantoin 100 mg twice daily'),
  (182, 70, 57, 145, '2026-12-03', 'Renal calculus', 'N20.0', 'Increased fluid intake; tamsulosin 0.2 mg'),
  (183, 48, 97, NULL, '2026-12-04', 'Ankle sprain', 'S93.4', 'RICE advice; ibuprofen 400 mg'),
  (184, 51, 3, 139, '2026-12-04', 'Essential hypertension', 'I10', 'Amlodipine 5 mg once daily'),
  (185, 132, 60, 128, '2026-12-05', 'Benign prostatic hyperplasia', 'N40', 'Tamsulosin 0.2 mg once daily'),
  (186, 184, 109, 135, '2026-12-05', 'Post-stroke rehabilitation', 'Z50.9', 'Physiotherapy three times weekly'),
  (187, 14, 17, NULL, '2026-12-06', 'Acute bronchitis', 'J20.9', 'Ambroxol 30 mg three times daily'),
  (188, 133, 44, NULL, '2026-12-07', 'Lumbar disc herniation', 'M51.2', 'Physiotherapy; celecoxib 200 mg once daily'),
  (189, 16, 80, 126, '2026-12-07', 'Allergic rhinitis', 'J30.4', 'Mometasone nasal spray once daily'),
  (190, 71, 96, 140, '2026-12-07', 'Dental caries', 'K02.9', 'Composite filling'),
  (191, 97, 64, 149, '2026-12-07', 'Polycystic ovary syndrome', 'E28.2', 'Lifestyle advice; review in 3 months'),
  (192, 142, 57, 130, '2026-12-08', 'Renal calculus', 'N20.0', 'Increased fluid intake; tamsulosin 0.2 mg'),
  (193, 67, 39, 144, '2026-12-08', 'Inguinal hernia', 'K40.9', 'Elective hernia repair; analgesia'),
  (194, 41, 43, 147, '2026-12-08', 'Knee osteoarthritis', 'M17.9', 'Glucosamine; physiotherapy'),
  (195, 171, 47, 132, '2026-12-09', 'Distal radius fracture', 'S52.5', 'Cast immobilisation for 6 weeks'),
  (196, 199, 110, 148, '2026-12-09', 'Frozen shoulder', 'M75.0', 'Physiotherapy; home exercises'),
  (197, 38, 38, NULL, '2026-12-11', 'Inguinal hernia', 'K40.9', 'Elective hernia repair; analgesia'),
  (198, 57, 105, 133, '2026-12-11', 'Lung cancer (chemotherapy cycle)', 'C34.9', 'Chemotherapy cycle as planned'),
  (199, 62, 54, 141, '2026-12-12', 'Concussion', 'S06.0', 'Observation; paracetamol as needed'),
  (200, 168, 68, NULL, '2026-12-13', 'Acute gastroenteritis', 'A09', 'Oral rehydration salts');

-- billing (200 rows, one per medical record; total_amount is generated)
INSERT INTO billing (bill_id, record_id, bill_date, consultation_fee, medicine_fee, test_fee, insurance_covered, payment_status, payment_method, paid_at) VALUES
  (1, 1, '2026-09-03', 10.00, 301.75, 0.00, 171.46, 'Unpaid', NULL, NULL),
  (2, 2, '2026-09-03', 20.00, 60.92, 260.50, 238.99, 'Paid', 'Alipay', '2026-09-03 17:07:00'),
  (3, 3, '2026-09-04', 20.00, 117.28, 60.50, 138.45, 'Partially Paid', 'Alipay', '2026-09-04 12:07:00'),
  (4, 4, '2026-09-04', 35.00, 221.69, 260.00, 361.68, 'Paid', 'Alipay', '2026-09-04 11:07:00'),
  (5, 5, '2026-09-04', 10.00, 201.44, 0.00, 116.29, 'Paid', 'WeChat Pay', '2026-09-04 12:15:00'),
  (6, 6, '2026-09-04', 20.00, 39.23, 120.50, 98.85, 'Paid', 'Alipay', '2026-09-04 17:00:00'),
  (7, 7, '2026-09-04', 50.00, 47.30, 0.00, 77.84, 'Paid', 'Bank Card', '2026-09-04 10:44:00'),
  (8, 8, '2026-09-07', 20.00, 65.67, 60.50, 116.94, 'Paid', 'Cash', '2026-09-07 16:51:00'),
  (9, 9, '2026-09-05', 10.00, 8.83, 0.00, 10.36, 'Paid', 'Alipay', '2026-09-05 09:04:00'),
  (10, 10, '2026-09-06', 10.00, 40.45, 180.50, 161.66, 'Paid', 'Alipay', '2026-09-06 12:44:00'),
  (11, 11, '2026-09-06', 35.00, 279.96, 0.50, 220.82, 'Partially Paid', 'Bank Card', '2026-09-06 16:15:00'),
  (12, 12, '2026-09-07', 10.00, 189.79, 60.00, 181.85, 'Paid', 'WeChat Pay', '2026-09-07 14:46:00'),
  (13, 13, '2026-09-08', 20.00, 135.57, 120.00, 151.56, 'Unpaid', NULL, NULL),
  (14, 14, '2026-09-09', 10.00, 224.54, 0.50, 0.00, 'Unpaid', NULL, NULL),
  (15, 15, '2026-09-09', 20.00, 278.96, 60.50, 251.62, 'Paid', 'WeChat Pay', '2026-09-09 17:33:00'),
  (16, 16, '2026-09-10', 20.00, 332.94, 420.00, 425.12, 'Paid', 'Alipay', '2026-09-10 16:21:00'),
  (17, 17, '2026-09-10', 10.00, 327.28, 1500.00, 1010.50, 'Paid', 'Alipay', '2026-09-10 17:34:00'),
  (18, 18, '2026-09-10', 10.00, 168.81, 260.00, 351.05, 'Paid', 'Cash', '2026-09-10 11:33:00'),
  (19, 19, '2026-09-10', 10.00, 45.62, 680.00, 404.59, 'Paid', 'Alipay', '2026-09-10 13:41:00'),
  (20, 20, '2026-09-11', 20.00, 127.05, 260.00, 284.94, 'Paid', 'WeChat Pay', '2026-09-11 11:21:00'),
  (21, 21, '2026-09-10', 20.00, 296.04, 260.00, 403.23, 'Paid', 'Bank Card', '2026-09-10 13:04:00'),
  (22, 22, '2026-09-10', 10.00, 311.56, 0.00, 225.09, 'Partially Paid', 'WeChat Pay', '2026-09-10 15:19:00'),
  (23, 23, '2026-09-11', 10.00, 265.91, 180.50, 251.03, 'Paid', 'Bank Card', '2026-09-11 15:59:00'),
  (24, 24, '2026-09-12', 50.00, 239.40, 1500.50, 1252.93, 'Partially Paid', 'Cash', '2026-09-12 14:46:00'),
  (25, 25, '2026-09-11', 20.00, 253.83, 260.00, 373.68, 'Paid', 'Alipay', '2026-09-11 09:57:00'),
  (26, 26, '2026-09-12', 10.00, 63.78, 680.00, 527.65, 'Partially Paid', 'Cash', '2026-09-12 16:09:00'),
  (27, 27, '2026-09-12', 10.00, 53.77, 45.50, 76.49, 'Paid', 'Alipay', '2026-09-12 09:29:00'),
  (28, 28, '2026-09-13', 10.00, 212.81, 120.00, 239.97, 'Paid', 'Cash', '2026-09-13 10:57:00'),
  (29, 29, '2026-09-15', 50.00, 286.17, 680.50, 711.67, 'Paid', 'Alipay', '2026-09-15 17:31:00'),
  (30, 30, '2026-09-15', 10.00, 60.25, 0.00, 56.20, 'Paid', 'Cash', '2026-09-15 13:23:00'),
  (31, 31, '2026-09-17', 20.00, 346.88, 0.00, 201.78, 'Paid', 'WeChat Pay', '2026-09-17 16:46:00'),
  (32, 32, '2026-09-16', 35.00, 273.95, 60.50, 0.00, 'Paid', 'Alipay', '2026-09-16 09:58:00'),
  (33, 33, '2026-09-17', 10.00, 151.59, 420.00, 407.11, 'Partially Paid', 'Alipay', '2026-09-17 11:33:00'),
  (34, 34, '2026-09-17', 35.00, 181.40, 0.50, 0.00, 'Unpaid', NULL, NULL),
  (35, 35, '2026-09-17', 10.00, 334.04, 120.50, 255.50, 'Paid', 'Cash', '2026-09-17 14:01:00'),
  (36, 36, '2026-09-18', 10.00, 79.35, 45.50, 94.39, 'Paid', 'WeChat Pay', '2026-09-18 11:40:00'),
  (37, 37, '2026-09-18', 20.00, 69.14, 1620.50, 1196.75, 'Partially Paid', 'Alipay', '2026-09-18 14:03:00'),
  (38, 38, '2026-09-18', 20.00, 124.47, 0.50, 79.73, 'Paid', 'Bank Card', '2026-09-18 10:02:00'),
  (39, 39, '2026-09-19', 10.00, 205.37, 0.00, 118.45, 'Partially Paid', 'Alipay', '2026-09-19 16:38:00'),
  (40, 40, '2026-09-20', 35.00, 145.41, 680.50, 473.50, 'Paid', 'Alipay', '2026-09-20 13:16:00'),
  (41, 41, '2026-09-20', 10.00, 267.64, 60.50, 185.98, 'Unpaid', NULL, NULL),
  (42, 42, '2026-09-21', 50.00, 87.83, 0.00, 75.81, 'Paid', 'Alipay', '2026-09-21 09:40:00'),
  (43, 43, '2026-09-21', 20.00, 300.95, 120.00, 242.52, 'Paid', 'Cash', '2026-09-21 10:05:00'),
  (44, 44, '2026-09-23', 10.00, 126.51, 60.50, 137.91, 'Paid', 'WeChat Pay', '2026-09-23 11:57:00'),
  (45, 45, '2026-09-24', 20.00, 247.19, 180.00, 313.03, 'Paid', 'Alipay', '2026-09-24 16:49:00'),
  (46, 46, '2026-09-24', 20.00, 344.48, 180.50, 381.49, 'Paid', 'Cash', '2026-09-24 10:50:00'),
  (47, 47, '2026-09-27', 10.00, 265.79, 680.50, 525.96, 'Partially Paid', 'Cash', '2026-09-27 14:29:00'),
  (48, 48, '2026-09-26', 20.00, 265.28, 180.00, 255.90, 'Partially Paid', 'Bank Card', '2026-09-26 11:26:00'),
  (49, 49, '2026-09-28', 20.00, 294.76, 180.00, 346.33, 'Paid', 'Cash', '2026-09-28 13:04:00'),
  (50, 50, '2026-09-28', 35.00, 246.21, 45.00, 228.35, 'Paid', 'Alipay', '2026-09-28 11:32:00'),
  (51, 51, '2026-09-28', 20.00, 373.33, 0.00, 216.33, 'Unpaid', NULL, NULL),
  (52, 52, '2026-09-29', 10.00, 292.96, 0.00, 212.07, 'Paid', 'Alipay', '2026-09-29 15:41:00'),
  (53, 53, '2026-09-29', 35.00, 136.47, 420.00, 473.18, 'Partially Paid', 'Alipay', '2026-09-29 11:24:00'),
  (54, 54, '2026-09-29', 20.00, 329.54, 120.50, 258.52, 'Paid', 'Alipay', '2026-09-29 15:35:00'),
  (55, 55, '2026-10-02', 10.00, 20.49, 0.50, 21.69, 'Unpaid', NULL, NULL),
  (56, 56, '2026-10-02', 35.00, 98.76, 120.50, 177.98, 'Paid', 'WeChat Pay', '2026-10-02 12:18:00'),
  (57, 57, '2026-10-02', 35.00, 245.40, 60.50, 272.72, 'Paid', 'Cash', '2026-10-02 14:37:00'),
  (58, 58, '2026-10-04', 10.00, 217.52, 45.00, 218.02, 'Paid', 'WeChat Pay', '2026-10-04 10:06:00'),
  (59, 59, '2026-10-05', 20.00, 371.05, 60.00, 315.74, 'Unpaid', NULL, NULL),
  (60, 60, '2026-10-06', 35.00, 338.93, 45.00, 230.41, 'Paid', 'WeChat Pay', '2026-10-06 15:14:00'),
  (61, 61, '2026-10-07', 35.00, 339.21, 680.50, 580.09, 'Paid', 'Bank Card', '2026-10-07 12:20:00'),
  (62, 62, '2026-10-07', 35.00, 190.65, 45.50, 216.92, 'Paid', 'WeChat Pay', '2026-10-07 10:42:00'),
  (63, 63, '2026-10-08', 20.00, 292.09, 120.00, 237.65, 'Paid', 'Alipay', '2026-10-08 17:19:00'),
  (64, 64, '2026-10-10', 10.00, 48.81, 0.00, 41.17, 'Paid', 'Bank Card', '2026-10-10 16:08:00'),
  (65, 65, '2026-10-09', 10.00, 61.93, 0.50, 57.94, 'Unpaid', NULL, NULL),
  (66, 66, '2026-10-10', 20.00, 255.08, 0.50, 192.91, 'Paid', 'Bank Card', '2026-10-10 15:22:00'),
  (67, 67, '2026-10-10', 20.00, 132.27, 260.00, 288.59, 'Paid', 'Alipay', '2026-10-10 14:46:00'),
  (68, 68, '2026-10-10', 35.00, 119.71, 260.50, 290.65, 'Paid', 'Alipay', '2026-10-10 17:53:00'),
  (69, 69, '2026-10-12', 10.00, 104.15, 420.00, 0.00, 'Paid', 'Cash', '2026-10-12 17:30:00'),
  (70, 70, '2026-10-10', 35.00, 23.93, 680.00, 406.41, 'Paid', 'Bank Card', '2026-10-10 09:11:00'),
  (71, 71, '2026-10-11', 10.00, 146.00, 60.50, 119.08, 'Paid', 'Cash', '2026-10-11 09:06:00'),
  (72, 72, '2026-10-12', 10.00, 316.10, 420.00, 522.27, 'Paid', 'Cash', '2026-10-12 09:55:00'),
  (73, 73, '2026-10-12', 20.00, 275.37, 45.50, 238.61, 'Paid', 'Alipay', '2026-10-12 14:09:00'),
  (74, 74, '2026-10-13', 20.00, 27.43, 45.00, 50.84, 'Paid', 'WeChat Pay', '2026-10-13 16:25:00'),
  (75, 75, '2026-10-13', 20.00, 301.02, 260.50, 465.22, 'Unpaid', NULL, NULL),
  (76, 76, '2026-10-15', 35.00, 191.24, 120.50, 242.72, 'Paid', 'WeChat Pay', '2026-10-15 11:30:00'),
  (77, 77, '2026-10-15', 20.00, 256.91, 420.00, 383.30, 'Paid', 'Bank Card', '2026-10-15 13:25:00'),
  (78, 78, '2026-10-15', 35.00, 95.95, 0.00, 72.02, 'Paid', 'Alipay', '2026-10-15 15:10:00'),
  (79, 79, '2026-10-15', 50.00, 175.03, 120.50, 190.04, 'Paid', 'Bank Card', '2026-10-15 15:39:00'),
  (80, 80, '2026-10-15', 50.00, 207.87, 2180.00, 1340.83, 'Paid', 'Alipay', '2026-10-15 10:04:00'),
  (81, 81, '2026-10-18', 20.00, 215.51, 260.50, 347.21, 'Paid', 'Cash', '2026-10-18 10:43:00'),
  (82, 82, '2026-10-17', 50.00, 122.49, 420.00, 325.87, 'Paid', 'Bank Card', '2026-10-17 14:54:00'),
  (83, 83, '2026-10-16', 20.00, 121.60, 0.50, 113.68, 'Paid', 'Cash', '2026-10-16 13:15:00'),
  (84, 84, '2026-10-17', 20.00, 326.71, 680.50, 719.05, 'Paid', 'WeChat Pay', '2026-10-17 09:36:00'),
  (85, 85, '2026-10-17', 35.00, 49.79, 60.00, 101.35, 'Partially Paid', 'WeChat Pay', '2026-10-17 09:49:00'),
  (86, 86, '2026-10-17', 50.00, 295.42, 0.50, 190.26, 'Paid', 'Bank Card', '2026-10-17 09:20:00'),
  (87, 87, '2026-10-17', 35.00, 224.84, 60.50, 176.19, 'Paid', 'Alipay', '2026-10-17 13:10:00'),
  (88, 88, '2026-10-18', 10.00, 117.15, 420.50, 383.35, 'Unpaid', NULL, NULL),
  (89, 89, '2026-10-19', 10.00, 324.25, 60.00, 315.40, 'Paid', 'Bank Card', '2026-10-19 10:16:00'),
  (90, 90, '2026-10-19', 20.00, 123.51, 0.50, 100.81, 'Paid', 'WeChat Pay', '2026-10-19 11:08:00'),
  (91, 91, '2026-10-19', 35.00, 251.16, 0.00, 157.39, 'Paid', 'Alipay', '2026-10-19 14:22:00'),
  (92, 92, '2026-10-21', 10.00, 135.40, 120.00, 212.32, 'Paid', 'WeChat Pay', '2026-10-21 11:05:00'),
  (93, 93, '2026-10-21', 20.00, 376.37, 260.50, 361.28, 'Paid', 'WeChat Pay', '2026-10-21 17:35:00'),
  (94, 94, '2026-10-21', 50.00, 13.63, 180.50, 134.27, 'Partially Paid', 'Cash', '2026-10-21 17:25:00'),
  (95, 95, '2026-10-20', 20.00, 310.40, 680.00, 555.72, 'Paid', 'WeChat Pay', '2026-10-20 16:33:00'),
  (96, 96, '2026-10-23', 20.00, 109.22, 0.00, 90.45, 'Partially Paid', 'WeChat Pay', '2026-10-23 13:50:00'),
  (97, 97, '2026-10-23', 35.00, 362.35, 60.50, 251.82, 'Paid', 'Bank Card', '2026-10-23 09:04:00'),
  (98, 98, '2026-10-21', 35.00, 65.84, 180.50, 196.94, 'Paid', 'WeChat Pay', '2026-10-21 09:31:00'),
  (99, 99, '2026-10-21', 35.00, 237.20, 0.00, 190.54, 'Paid', 'WeChat Pay', '2026-10-21 12:08:00'),
  (100, 100, '2026-10-23', 35.00, 313.09, 0.50, 244.01, 'Partially Paid', 'Bank Card', '2026-10-23 09:58:00'),
  (101, 101, '2026-10-23', 20.00, 348.53, 680.50, 734.32, 'Unpaid', NULL, NULL),
  (102, 102, '2026-10-22', 10.00, 97.58, 260.00, 202.17, 'Paid', 'Cash', '2026-10-22 10:33:00'),
  (103, 103, '2026-10-23', 10.00, 11.80, 60.00, 57.26, 'Paid', 'WeChat Pay', '2026-10-23 15:48:00'),
  (104, 104, '2026-10-22', 10.00, 30.04, 180.50, 176.43, 'Unpaid', NULL, NULL),
  (105, 105, '2026-10-25', 35.00, 40.03, 260.00, 184.27, 'Paid', 'Bank Card', '2026-10-25 14:01:00'),
  (106, 106, '2026-10-25', 10.00, 194.39, 120.50, 178.69, 'Paid', 'Alipay', '2026-10-25 17:28:00'),
  (107, 107, '2026-10-25', 20.00, 125.53, 260.00, 283.87, 'Paid', 'Cash', '2026-10-25 17:24:00'),
  (108, 108, '2026-10-29', 10.00, 77.48, 680.50, 422.39, 'Partially Paid', 'WeChat Pay', '2026-10-29 09:14:00'),
  (109, 109, '2026-10-28', 10.00, 323.39, 60.50, 275.72, 'Paid', 'Cash', '2026-10-28 09:07:00'),
  (110, 110, '2026-10-27', 50.00, 142.37, 420.00, 428.66, 'Paid', 'WeChat Pay', '2026-10-27 15:03:00'),
  (111, 111, '2026-10-29', 20.00, 61.36, 120.50, 161.49, 'Paid', 'Alipay', '2026-10-29 17:53:00'),
  (112, 112, '2026-10-28', 10.00, 256.65, 60.50, 229.00, 'Paid', 'Alipay', '2026-10-28 17:51:00'),
  (113, 113, '2026-10-28', 20.00, 360.67, 60.00, 0.00, 'Paid', 'Bank Card', '2026-10-28 17:16:00'),
  (114, 114, '2026-10-28', 35.00, 110.44, 1560.50, 1364.75, 'Unpaid', NULL, NULL),
  (115, 115, '2026-10-31', 35.00, 91.30, 420.50, 382.76, 'Paid', 'Alipay', '2026-10-31 17:47:00'),
  (116, 116, '2026-10-29', 50.00, 156.31, 60.00, 186.42, 'Paid', 'WeChat Pay', '2026-10-29 16:40:00'),
  (117, 117, '2026-10-29', 20.00, 90.27, 260.50, 259.54, 'Partially Paid', 'Cash', '2026-10-29 10:34:00'),
  (118, 118, '2026-10-30', 10.00, 162.00, 260.50, 346.00, 'Paid', 'Bank Card', '2026-10-30 11:42:00'),
  (119, 119, '2026-10-29', 10.00, 203.44, 680.50, 625.76, 'Paid', 'Cash', '2026-10-29 17:52:00'),
  (120, 120, '2026-10-30', 10.00, 147.67, 420.50, 317.99, 'Paid', 'Alipay', '2026-10-30 16:14:00'),
  (121, 121, '2026-10-30', 10.00, 14.55, 120.50, 116.04, 'Unpaid', NULL, NULL),
  (122, 122, '2026-11-02', 50.00, 196.99, 60.00, 0.00, 'Paid', 'Alipay', '2026-11-02 13:52:00'),
  (123, 123, '2026-11-04', 10.00, 217.02, 680.50, 635.26, 'Paid', 'Alipay', '2026-11-04 15:18:00'),
  (124, 124, '2026-11-03', 10.00, 56.80, 0.00, 46.76, 'Partially Paid', 'Bank Card', '2026-11-03 13:46:00'),
  (125, 125, '2026-11-04', 10.00, 57.60, 60.50, 89.67, 'Paid', 'WeChat Pay', '2026-11-04 16:48:00'),
  (126, 126, '2026-11-02', 20.00, 292.89, 420.00, 403.09, 'Paid', 'Alipay', '2026-11-02 14:19:00'),
  (127, 127, '2026-11-02', 20.00, 187.74, 0.00, 114.26, 'Unpaid', NULL, NULL),
  (128, 128, '2026-11-03', 20.00, 146.51, 0.00, 91.58, 'Paid', 'Cash', '2026-11-03 14:37:00'),
  (129, 129, '2026-11-05', 20.00, 95.51, 45.00, 112.36, 'Paid', 'Cash', '2026-11-05 14:49:00'),
  (130, 130, '2026-11-04', 10.00, 6.45, 680.00, 487.51, 'Paid', 'WeChat Pay', '2026-11-04 15:47:00'),
  (131, 131, '2026-11-07', 10.00, 325.07, 0.00, 184.29, 'Paid', 'WeChat Pay', '2026-11-07 15:29:00'),
  (132, 132, '2026-11-05', 10.00, 102.14, 0.00, 89.71, 'Paid', 'Alipay', '2026-11-05 12:38:00'),
  (133, 133, '2026-11-07', 50.00, 138.27, 680.00, 607.79, 'Paid', 'WeChat Pay', '2026-11-07 15:15:00'),
  (134, 134, '2026-11-07', 20.00, 94.17, 180.50, 235.74, 'Unpaid', NULL, NULL),
  (135, 135, '2026-11-08', 50.00, 127.76, 120.50, 0.00, 'Paid', 'WeChat Pay', '2026-11-08 13:30:00'),
  (136, 136, '2026-11-10', 20.00, 20.79, 2180.00, 1554.55, 'Paid', 'Cash', '2026-11-10 09:56:00'),
  (137, 137, '2026-11-09', 50.00, 101.10, 120.00, 0.00, 'Unpaid', NULL, NULL),
  (138, 138, '2026-11-11', 20.00, 164.08, 60.50, 171.21, 'Paid', 'Alipay', '2026-11-11 13:18:00'),
  (139, 139, '2026-11-13', 50.00, 2.75, 0.50, 29.29, 'Paid', 'WeChat Pay', '2026-11-13 09:22:00'),
  (140, 140, '2026-11-13', 35.00, 180.55, 420.00, 349.55, 'Paid', 'Alipay', '2026-11-13 15:03:00'),
  (141, 141, '2026-11-16', 10.00, 174.85, 60.50, 171.74, 'Paid', 'Alipay', '2026-11-16 13:32:00'),
  (142, 142, '2026-11-14', 20.00, 289.27, 260.50, 313.37, 'Paid', 'WeChat Pay', '2026-11-14 15:16:00'),
  (143, 143, '2026-11-14', 20.00, 285.66, 420.50, 508.31, 'Paid', 'Bank Card', '2026-11-14 09:14:00'),
  (144, 144, '2026-11-15', 35.00, 169.73, 420.00, 343.60, 'Partially Paid', 'WeChat Pay', '2026-11-15 14:51:00'),
  (145, 145, '2026-11-15', 10.00, 244.22, 45.50, 209.80, 'Paid', 'Cash', '2026-11-15 13:22:00'),
  (146, 146, '2026-11-16', 35.00, 16.67, 180.50, 162.52, 'Paid', 'WeChat Pay', '2026-11-16 16:18:00'),
  (147, 147, '2026-11-16', 35.00, 258.85, 0.50, 206.05, 'Paid', 'Cash', '2026-11-16 10:08:00'),
  (148, 148, '2026-11-16', 50.00, 311.37, 420.50, 430.03, 'Partially Paid', 'Bank Card', '2026-11-16 17:57:00'),
  (149, 149, '2026-11-18', 35.00, 36.74, 420.00, 344.22, 'Paid', 'Cash', '2026-11-18 15:52:00'),
  (150, 150, '2026-11-17', 35.00, 251.26, 60.00, 242.38, 'Paid', 'Alipay', '2026-11-17 13:13:00'),
  (151, 151, '2026-11-18', 50.00, 340.23, 0.00, 273.16, 'Unpaid', NULL, NULL),
  (152, 152, '2026-11-18', 20.00, 68.11, 45.00, 73.21, 'Unpaid', NULL, NULL),
  (153, 153, '2026-11-20', 10.00, 242.64, 180.00, 237.95, 'Paid', 'Alipay', '2026-11-20 15:11:00'),
  (154, 154, '2026-11-20', 10.00, 238.65, 0.00, 136.76, 'Unpaid', NULL, NULL),
  (155, 155, '2026-11-21', 20.00, 307.42, 0.50, 229.54, 'Paid', 'WeChat Pay', '2026-11-21 13:16:00'),
  (156, 156, '2026-11-21', 20.00, 249.51, 260.00, 0.00, 'Paid', 'Bank Card', '2026-11-21 16:25:00'),
  (157, 157, '2026-11-22', 20.00, 293.74, 0.00, 172.56, 'Paid', 'Bank Card', '2026-11-22 11:19:00'),
  (158, 158, '2026-11-22', 10.00, 301.62, 2180.50, 1744.48, 'Partially Paid', 'Bank Card', '2026-11-22 17:04:00'),
  (159, 159, '2026-11-24', 20.00, 66.17, 420.00, 354.32, 'Unpaid', NULL, NULL),
  (160, 160, '2026-11-24', 20.00, 348.99, 260.50, 440.64, 'Paid', 'Alipay', '2026-11-24 11:16:00'),
  (161, 161, '2026-11-24', 20.00, 91.50, 260.50, 297.60, 'Paid', 'WeChat Pay', '2026-11-24 15:10:00'),
  (162, 162, '2026-11-25', 20.00, 151.19, 420.50, 414.18, 'Paid', 'Alipay', '2026-11-25 13:46:00'),
  (163, 163, '2026-11-25', 10.00, 164.48, 420.00, 326.96, 'Paid', 'Bank Card', '2026-11-25 12:45:00'),
  (164, 164, '2026-11-25', 20.00, 267.96, 0.00, 158.38, 'Paid', 'WeChat Pay', '2026-11-25 17:52:00'),
  (165, 165, '2026-11-26', 20.00, 186.03, 420.50, 438.57, 'Paid', 'WeChat Pay', '2026-11-26 17:52:00'),
  (166, 166, '2026-11-27', 10.00, 326.75, 120.00, 319.72, 'Paid', 'Bank Card', '2026-11-27 16:37:00'),
  (167, 167, '2026-11-28', 50.00, 235.81, 60.50, 242.42, 'Paid', 'WeChat Pay', '2026-11-28 10:19:00'),
  (168, 168, '2026-11-30', 50.00, 259.13, 0.50, 170.30, 'Paid', 'Alipay', '2026-11-30 15:03:00'),
  (169, 169, '2026-12-02', 35.00, 155.83, 260.50, 315.93, 'Paid', 'Cash', '2026-12-02 11:21:00'),
  (170, 170, '2026-12-01', 20.00, 128.56, 45.00, 135.49, 'Unpaid', NULL, NULL),
  (171, 171, '2026-12-01', 20.00, 347.25, 0.50, 257.43, 'Paid', 'Alipay', '2026-12-01 14:27:00'),
  (172, 172, '2026-12-01', 50.00, 41.86, 45.50, 96.15, 'Unpaid', NULL, NULL),
  (173, 173, '2026-12-03', 50.00, 131.50, 260.50, 243.10, 'Paid', 'Alipay', '2026-12-03 14:28:00'),
  (174, 174, '2026-12-01', 50.00, 376.45, 420.50, 465.82, 'Partially Paid', 'Bank Card', '2026-12-01 09:46:00'),
  (175, 175, '2026-12-03', 10.00, 0.79, 60.50, 39.21, 'Paid', 'Bank Card', '2026-12-03 17:17:00'),
  (176, 176, '2026-12-02', 50.00, 157.09, 0.00, 0.00, 'Paid', 'Alipay', '2026-12-02 10:46:00'),
  (177, 177, '2026-12-03', 10.00, 143.31, 420.00, 401.32, 'Unpaid', NULL, NULL),
  (178, 178, '2026-12-02', 20.00, 135.44, 260.00, 332.35, 'Paid', 'Bank Card', '2026-12-02 15:01:00'),
  (179, 179, '2026-12-05', 35.00, 196.56, 180.50, 0.00, 'Paid', 'Cash', '2026-12-05 10:36:00'),
  (180, 180, '2026-12-03', 50.00, 305.73, 420.50, 543.36, 'Paid', 'Alipay', '2026-12-03 10:47:00'),
  (181, 181, '2026-12-03', 50.00, 295.92, 260.00, 484.74, 'Paid', 'Cash', '2026-12-03 15:48:00'),
  (182, 182, '2026-12-03', 20.00, 273.68, 180.00, 260.52, 'Unpaid', NULL, NULL),
  (183, 183, '2026-12-05', 50.00, 69.58, 60.50, 144.06, 'Unpaid', NULL, NULL),
  (184, 184, '2026-12-04', 20.00, 234.97, 60.00, 0.00, 'Paid', 'Alipay', '2026-12-04 09:03:00'),
  (185, 185, '2026-12-06', 10.00, 63.62, 0.00, 51.53, 'Paid', 'Alipay', '2026-12-06 09:46:00'),
  (186, 186, '2026-12-07', 50.00, 290.29, 45.50, 0.00, 'Paid', 'Alipay', '2026-12-07 16:25:00'),
  (187, 187, '2026-12-07', 10.00, 279.68, 420.50, 390.60, 'Paid', 'WeChat Pay', '2026-12-07 13:26:00'),
  (188, 188, '2026-12-07', 35.00, 298.26, 180.50, 282.57, 'Unpaid', NULL, NULL),
  (189, 189, '2026-12-07', 35.00, 102.12, 45.50, 0.00, 'Unpaid', NULL, NULL),
  (190, 190, '2026-12-07', 10.00, 320.26, 180.50, 408.61, 'Paid', 'Bank Card', '2026-12-07 14:31:00'),
  (191, 191, '2026-12-07', 20.00, 192.90, 680.50, 491.37, 'Paid', 'Alipay', '2026-12-07 13:48:00'),
  (192, 192, '2026-12-10', 20.00, 318.92, 60.00, 279.24, 'Unpaid', NULL, NULL),
  (193, 193, '2026-12-08', 20.00, 254.93, 0.50, 0.00, 'Unpaid', NULL, NULL),
  (194, 194, '2026-12-08', 50.00, 0.25, 60.00, 77.17, 'Unpaid', NULL, NULL),
  (195, 195, '2026-12-11', 10.00, 285.39, 180.00, 332.77, 'Unpaid', NULL, NULL),
  (196, 196, '2026-12-09', 35.00, 205.04, 0.50, 192.43, 'Paid', 'WeChat Pay', '2026-12-09 14:21:00'),
  (197, 197, '2026-12-11', 35.00, 191.82, 180.00, 223.75, 'Unpaid', NULL, NULL),
  (198, 198, '2026-12-11', 20.00, 311.70, 1500.50, 1282.54, 'Paid', 'Alipay', '2026-12-11 14:30:00'),
  (199, 199, '2026-12-14', 10.00, 140.35, 60.50, 115.97, 'Unpaid', NULL, NULL),
  (200, 200, '2026-12-13', 35.00, 7.06, 260.50, 166.41, 'Paid', 'Alipay', '2026-12-13 17:26:00');

-- =====================================================================
--  PART 3  VERIFICATION
-- =====================================================================

-- 3.1 Row count of every table (all must be <= 200)
SELECT 'departments' AS table_name, COUNT(*) AS row_count FROM departments
UNION ALL SELECT 'doctors',         COUNT(*) FROM doctors
UNION ALL SELECT 'patients',        COUNT(*) FROM patients
UNION ALL SELECT 'appointments',    COUNT(*) FROM appointments
UNION ALL SELECT 'medical_records', COUNT(*) FROM medical_records
UNION ALL SELECT 'billing',         COUNT(*) FROM billing;

-- 3.2 Referential check: every bill traces back to a patient and a department
SELECT COUNT(*) AS bills_fully_linked
FROM billing b
JOIN medical_records r ON r.record_id  = b.record_id
JOIN patients        p ON p.patient_id = r.patient_id
JOIN doctors         d ON d.doctor_id  = r.doctor_id
JOIN departments    dp ON dp.dept_id   = d.dept_id;

-- 3.3 Constraint tests. Each statement below is expected to FAIL.
--     The helper procedure runs a statement, catches the error and reports it,
--     so the rest of the script keeps running.
DROP PROCEDURE IF EXISTS try_statement;
DELIMITER //
CREATE PROCEDURE try_statement(IN test_name VARCHAR(80), IN stmt TEXT)
BEGIN
    DECLARE err_no  INT DEFAULT 0;
    DECLARE err_msg TEXT DEFAULT '';
    DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 err_no = MYSQL_ERRNO, err_msg = MESSAGE_TEXT;
    END;
    SET @s = stmt;
    PREPARE p FROM @s;
    EXECUTE p;
    DEALLOCATE PREPARE p;
    SELECT test_name AS test,
           IF(err_no = 0, 'ACCEPTED (unexpected)', 'REJECTED (as expected)') AS outcome,
           err_no AS error_code, err_msg AS message;
END //
DELIMITER ;

START TRANSACTION;
CALL try_statement('FK: appointment for a non-existent patient',
     "INSERT INTO appointments (patient_id, doctor_id, appointment_date, appointment_time) VALUES (9999, 1, '2026-12-28', '09:00:00')");
CALL try_statement('UNIQUE: double-booking the same doctor slot',
     "INSERT INTO appointments (patient_id, doctor_id, appointment_date, appointment_time, status) SELECT 1, doctor_id, appointment_date, appointment_time, 'Scheduled' FROM appointments WHERE appointment_id = 1");
CALL try_statement('CHECK: invalid appointment status',
     "UPDATE appointments SET status = 'Lost' WHERE appointment_id = 1");
CALL try_statement('CHECK: clinic time outside opening hours',
     "UPDATE appointments SET appointment_time = '22:00:00' WHERE appointment_id = 1");
CALL try_statement('CHECK: insurance covers more than the total',
     "UPDATE billing SET insurance_covered = total_amount + 1 WHERE bill_id = 1");
CALL try_statement('CHECK: bill marked Paid without a payment method',
     "UPDATE billing SET payment_status = 'Paid', payment_method = NULL, paid_at = NULL WHERE payment_status = 'Unpaid' LIMIT 1");
CALL try_statement('RESTRICT: deleting a department that still has doctors',
     "DELETE FROM departments WHERE dept_id = 1");
ROLLBACK;

-- =====================================================================
--  PART 4  PERFORMANCE ANALYSIS
--  Four typical queries are examined with EXPLAIN (estimated plan) and
--  EXPLAIN ANALYZE (actual execution, MySQL 8.0.18+), first without and
--  then with purpose-built secondary indexes.
--
--  Note: InnoDB automatically indexes primary keys, UNIQUE columns and
--  foreign key columns. The four queries therefore filter on columns that
--  are NOT covered by those automatic indexes.
-- =====================================================================

ANALYZE TABLE departments, doctors, patients, appointments, medical_records, billing;

-- ---------------------------------------------------------------------
-- 4.1  BEFORE adding indexes
-- ---------------------------------------------------------------------

-- Q1  Reception desk: look up a patient by full name
SELECT patient_id, last_name, first_name, gender, date_of_birth, phone
FROM patients
WHERE last_name = 'Sun' AND first_name = 'Li';

EXPLAIN
SELECT patient_id, last_name, first_name, gender, date_of_birth, phone
FROM patients
WHERE last_name = 'Sun' AND first_name = 'Li';

EXPLAIN ANALYZE
SELECT patient_id, last_name, first_name, gender, date_of_birth, phone
FROM patients
WHERE last_name = 'Sun' AND first_name = 'Li';

-- Q2  Outpatient clinic: list of scheduled appointments for one day
SELECT a.appointment_id, a.appointment_time,
       CONCAT(p.last_name, ' ', p.first_name) AS patient,
       CONCAT(d.last_name, ' ', d.first_name) AS doctor,
       dp.dept_name
FROM appointments a
JOIN patients    p  ON p.patient_id = a.patient_id
JOIN doctors     d  ON d.doctor_id  = a.doctor_id
JOIN departments dp ON dp.dept_id   = d.dept_id
WHERE a.appointment_date = '2026-12-21'
  AND a.status = 'Scheduled'
ORDER BY a.appointment_time;

EXPLAIN
SELECT a.appointment_id, a.appointment_time,
       CONCAT(p.last_name, ' ', p.first_name) AS patient,
       CONCAT(d.last_name, ' ', d.first_name) AS doctor,
       dp.dept_name
FROM appointments a
JOIN patients    p  ON p.patient_id = a.patient_id
JOIN doctors     d  ON d.doctor_id  = a.doctor_id
JOIN departments dp ON dp.dept_id   = d.dept_id
WHERE a.appointment_date = '2026-12-21'
  AND a.status = 'Scheduled'
ORDER BY a.appointment_time;

EXPLAIN ANALYZE
SELECT a.appointment_id, a.appointment_time,
       CONCAT(p.last_name, ' ', p.first_name) AS patient,
       CONCAT(d.last_name, ' ', d.first_name) AS doctor,
       dp.dept_name
FROM appointments a
JOIN patients    p  ON p.patient_id = a.patient_id
JOIN doctors     d  ON d.doctor_id  = a.doctor_id
JOIN departments dp ON dp.dept_id   = d.dept_id
WHERE a.appointment_date = '2026-12-21'
  AND a.status = 'Scheduled'
ORDER BY a.appointment_time;

-- Q3  Finance office: unpaid bills issued since 1 December, with amount due
SELECT b.bill_id, b.bill_date,
       CONCAT(p.last_name, ' ', p.first_name) AS patient, p.phone,
       b.total_amount, b.insurance_covered,
       b.total_amount - b.insurance_covered AS patient_due
FROM billing b
JOIN medical_records r ON r.record_id  = b.record_id
JOIN patients        p ON p.patient_id = r.patient_id
WHERE b.payment_status = 'Unpaid'
  AND b.bill_date >= '2026-12-01'
ORDER BY b.bill_date;

EXPLAIN
SELECT b.bill_id, b.bill_date,
       CONCAT(p.last_name, ' ', p.first_name) AS patient, p.phone,
       b.total_amount, b.insurance_covered,
       b.total_amount - b.insurance_covered AS patient_due
FROM billing b
JOIN medical_records r ON r.record_id  = b.record_id
JOIN patients        p ON p.patient_id = r.patient_id
WHERE b.payment_status = 'Unpaid'
  AND b.bill_date >= '2026-12-01'
ORDER BY b.bill_date;

EXPLAIN ANALYZE
SELECT b.bill_id, b.bill_date,
       CONCAT(p.last_name, ' ', p.first_name) AS patient, p.phone,
       b.total_amount, b.insurance_covered,
       b.total_amount - b.insurance_covered AS patient_due
FROM billing b
JOIN medical_records r ON r.record_id  = b.record_id
JOIN patients        p ON p.patient_id = r.patient_id
WHERE b.payment_status = 'Unpaid'
  AND b.bill_date >= '2026-12-01'
ORDER BY b.bill_date;

-- Q4  Hospital management: visits per department in November 2026
SELECT dp.dept_name,
       COUNT(*)                     AS visits,
       COUNT(DISTINCT r.patient_id) AS distinct_patients
FROM medical_records r
JOIN doctors     d  ON d.doctor_id = r.doctor_id
JOIN departments dp ON dp.dept_id  = d.dept_id
WHERE r.visit_date BETWEEN '2026-11-01' AND '2026-11-30'
GROUP BY dp.dept_name
ORDER BY visits DESC, dp.dept_name;

EXPLAIN
SELECT dp.dept_name,
       COUNT(*)                     AS visits,
       COUNT(DISTINCT r.patient_id) AS distinct_patients
FROM medical_records r
JOIN doctors     d  ON d.doctor_id = r.doctor_id
JOIN departments dp ON dp.dept_id  = d.dept_id
WHERE r.visit_date BETWEEN '2026-11-01' AND '2026-11-30'
GROUP BY dp.dept_name
ORDER BY visits DESC, dp.dept_name;

EXPLAIN ANALYZE
SELECT dp.dept_name,
       COUNT(*)                     AS visits,
       COUNT(DISTINCT r.patient_id) AS distinct_patients
FROM medical_records r
JOIN doctors     d  ON d.doctor_id = r.doctor_id
JOIN departments dp ON dp.dept_id  = d.dept_id
WHERE r.visit_date BETWEEN '2026-11-01' AND '2026-11-30'
GROUP BY dp.dept_name
ORDER BY visits DESC, dp.dept_name;

-- ---------------------------------------------------------------------
-- 4.2  CREATE INDEXES
-- ---------------------------------------------------------------------

-- Q1: composite index matching the equality conditions (leftmost prefix = last_name)
CREATE INDEX idx_patients_name    ON patients (last_name, first_name);

-- Q2: equality on date and status, then appointment_time so the rows come out
--     already sorted and the filesort disappears
CREATE INDEX idx_appt_date_status ON appointments (appointment_date, status, appointment_time);

-- Q3: equality column first, range column second
CREATE INDEX idx_bill_status_date ON billing (payment_status, bill_date);

-- Q4: covering index - the range column plus the two columns the query reads,
--     so the base table rows never need to be fetched
CREATE INDEX idx_record_visit     ON medical_records (visit_date, doctor_id, patient_id);

ANALYZE TABLE patients, appointments, billing, medical_records;

-- ---------------------------------------------------------------------
-- 4.3  AFTER adding indexes (same four queries)
-- ---------------------------------------------------------------------

EXPLAIN
SELECT patient_id, last_name, first_name, gender, date_of_birth, phone
FROM patients
WHERE last_name = 'Sun' AND first_name = 'Li';

EXPLAIN ANALYZE
SELECT patient_id, last_name, first_name, gender, date_of_birth, phone
FROM patients
WHERE last_name = 'Sun' AND first_name = 'Li';

EXPLAIN
SELECT a.appointment_id, a.appointment_time,
       CONCAT(p.last_name, ' ', p.first_name) AS patient,
       CONCAT(d.last_name, ' ', d.first_name) AS doctor,
       dp.dept_name
FROM appointments a
JOIN patients    p  ON p.patient_id = a.patient_id
JOIN doctors     d  ON d.doctor_id  = a.doctor_id
JOIN departments dp ON dp.dept_id   = d.dept_id
WHERE a.appointment_date = '2026-12-21'
  AND a.status = 'Scheduled'
ORDER BY a.appointment_time;

EXPLAIN ANALYZE
SELECT a.appointment_id, a.appointment_time,
       CONCAT(p.last_name, ' ', p.first_name) AS patient,
       CONCAT(d.last_name, ' ', d.first_name) AS doctor,
       dp.dept_name
FROM appointments a
JOIN patients    p  ON p.patient_id = a.patient_id
JOIN doctors     d  ON d.doctor_id  = a.doctor_id
JOIN departments dp ON dp.dept_id   = d.dept_id
WHERE a.appointment_date = '2026-12-21'
  AND a.status = 'Scheduled'
ORDER BY a.appointment_time;

EXPLAIN
SELECT b.bill_id, b.bill_date,
       CONCAT(p.last_name, ' ', p.first_name) AS patient, p.phone,
       b.total_amount, b.insurance_covered,
       b.total_amount - b.insurance_covered AS patient_due
FROM billing b
JOIN medical_records r ON r.record_id  = b.record_id
JOIN patients        p ON p.patient_id = r.patient_id
WHERE b.payment_status = 'Unpaid'
  AND b.bill_date >= '2026-12-01'
ORDER BY b.bill_date;

EXPLAIN ANALYZE
SELECT b.bill_id, b.bill_date,
       CONCAT(p.last_name, ' ', p.first_name) AS patient, p.phone,
       b.total_amount, b.insurance_covered,
       b.total_amount - b.insurance_covered AS patient_due
FROM billing b
JOIN medical_records r ON r.record_id  = b.record_id
JOIN patients        p ON p.patient_id = r.patient_id
WHERE b.payment_status = 'Unpaid'
  AND b.bill_date >= '2026-12-01'
ORDER BY b.bill_date;

EXPLAIN
SELECT dp.dept_name,
       COUNT(*)                     AS visits,
       COUNT(DISTINCT r.patient_id) AS distinct_patients
FROM medical_records r
JOIN doctors     d  ON d.doctor_id = r.doctor_id
JOIN departments dp ON dp.dept_id  = d.dept_id
WHERE r.visit_date BETWEEN '2026-11-01' AND '2026-11-30'
GROUP BY dp.dept_name
ORDER BY visits DESC, dp.dept_name;

EXPLAIN ANALYZE
SELECT dp.dept_name,
       COUNT(*)                     AS visits,
       COUNT(DISTINCT r.patient_id) AS distinct_patients
FROM medical_records r
JOIN doctors     d  ON d.doctor_id = r.doctor_id
JOIN departments dp ON dp.dept_id  = d.dept_id
WHERE r.visit_date BETWEEN '2026-11-01' AND '2026-11-30'
GROUP BY dp.dept_name
ORDER BY visits DESC, dp.dept_name;

-- 4.4  When the optimiser ignores an index
--      143 of 200 bills are 'Paid' (72%). Although idx_bill_status_date exists,
--      MySQL prefers a full table scan here (type = ALL), because reading most of
--      the table through an index costs more than scanning it directly.
EXPLAIN
SELECT * FROM billing
WHERE payment_status = 'Paid' AND bill_date >= '2026-09-01';

-- 4.5  All secondary indexes now defined in the schema
SELECT table_name, index_name,
       GROUP_CONCAT(column_name ORDER BY seq_in_index) AS columns_in_index,
       IF(non_unique = 0, 'UNIQUE', 'NON-UNIQUE') AS uniqueness
FROM information_schema.statistics
WHERE table_schema = 'hospital_db'
GROUP BY table_name, index_name, non_unique
ORDER BY table_name, index_name;

-- ---------------------------------------------------------------------
-- 4.6  Measuring average execution time (optional, run by hand)
--
--  Single runs of a sub-millisecond query are dominated by noise, so the
--  report uses averages from performance_schema over many executions:
--
--    TRUNCATE TABLE performance_schema.events_statements_summary_by_digest;
--    -- run the query many times (e.g. 2,000 times from a script)
--    SELECT DIGEST_TEXT, COUNT_STAR,
--           ROUND(AVG_TIMER_WAIT / 1e9, 4)       AS avg_ms,
--           SUM_ROWS_EXAMINED / COUNT_STAR      AS rows_examined_per_run
--    FROM performance_schema.events_statements_summary_by_digest
--    WHERE SCHEMA_NAME = 'hospital_db'
--    ORDER BY LAST_SEEN DESC;
--
--  To repeat the "before" measurement, drop the four indexes:
--    DROP INDEX idx_patients_name    ON patients;
--    DROP INDEX idx_appt_date_status ON appointments;
--    DROP INDEX idx_bill_status_date ON billing;
--    DROP INDEX idx_record_visit     ON medical_records;
-- ---------------------------------------------------------------------

-- End of script

