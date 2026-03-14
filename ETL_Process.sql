-- Assignment 2 – Create SQL Scripts for ETL

/*
	The goal is to extract, transform and load data from
	WorldWideImporters database to create a data warehouse	
	in 3 requirements, with the following goals in mind:
		◦ Readability by self-explanatory code and comments
        ◦ Simplicity in structure by avoiding unnecessary complexity
        ◦ simplicity in setup by hitting F5 once then everything is ready.
*/

-------------------- ░▒▓█ Requirement 1: Schema Design █▓▒░ --------------------

/*
	Objectives:
		Create:
			◦ Schema
			◦ Dimensions
			◦ Fact table(FK and index)
			◦ ETL tracking tables(ETL control metadata on both dim and fact) 

*/

-------------------- -═≡ Create Schema ≡═- --------------------

/* 
   Reason for Db Size: As mentioned in the requirement, a simple
   Star Schema Data warehouse is expected, therefore a smaller
   version of WWI DB with smaller numbers of tables is enough.
*/


-- Checks for DB existence and prevents accidental re-run


IF DB_ID('WWI_DW') IS NULL
BEGIN
	CREATE DATABASE WWI_DW;
END
ELSE
	PRINT('The provided database already exists!');
GO


-- Selects as active database

USE WWI_DW;
Go


-- Turns off messages for cleaner output & better performance

SET NOCOUNT ON;
GO


------------------ -═≡ Create Dimensions ≡═- ------------------

/*
    1. Create dimension tables
        ◦ DimDate
        ◦ DimCustomer
        ◦ DimProduct
        ◦ DimSalesPerson
    2. Create FactSales and inline foreign keys
    3. Create indexes
	4. Create tracking tables(for dims and facts)
*/


-- 1. DimDate table

/*
	Columns:
		◦ DateID as primary key
		◦ Calendar Date in full format 
		◦ Year, SMALLINT (2025)
		◦ Month(1-12), WeekDay(1-7), Week(1-53)
			and Day(1-31), Quarter(1-4) TINYINT
		◦ WeekDay starts with Monday
		◦ MonthName(januari-december) and WeekdayName
		   are in Swedish and QuarterName, NVARCHAR

	Metadata columns:
		◦ DimDate is static and excluded from tracking
*/


IF OBJECT_ID('dbo.DimDate', 'U') IS NULL
BEGIN
	CREATE TABLE dbo.DimDate
	(
		DateID INT PRIMARY KEY
		,[Date] DATE NOT NULL
		,[Year] SMALLINT NOT NULL
		,[Month] TINYINT NOT NULL
		,[MonthName] NVARCHAR(20) NOT NULL
		,[Weekday] TINYINT NOT NULL
		,[WeekdayName] NVARCHAR(20) NOT NULL
		,[Week] TINYINT NOT NULL
		,[Day] TINYINT NOT NULL
		,[Quarter] TINYINT NOT NULL
		,QuarterName NVARCHAR(5) NOT NULL
	)
END;
GO



-- 2. DimCustomer table

/*
	◦ Grain: one row per customer (WWI CustomerID)

	Main columns:
		◦ Only columns that are requested in the requirement

	Metadata columns:
		◦ DataSource stores the origin system where data comes from
		  This source table is single here, but it can be extended
		◦ LoadedAt records the timestamp when data is loaded into the target table.
		◦ OperationType for registering the type of ETL operation (Insert, Update, Delete).	
*/


IF OBJECT_ID('dbo.DimCustomer') IS NULL
BEGIN
	CREATE TABLE dbo.DimCustomer
	(
		CustomerID INT PRIMARY KEY
		,CustomerName NVARCHAR(150) NOT NULL
		,CustomerCategoryName NVARCHAR(100) NOT NULL
		,DataSource NVARCHAR(30) NULL
		,LoadedAt DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME()
		,OperationType VARCHAR(10) NULL
	)
END;
GO



-- 3. DimProduct table

/*
   ◦ Grain: one row per stock item

   Main columns:
		◦ ProductID is the surrogate key. It is used by
		  fact table and does not come from source table.
		  It is used to avoid SKU collisions 

        ◦ SKUNumber is the business key which comes from
		  StockItemID, located in the WWI's Warehouse table.

		◦ For brevity and simplicity, I've avoided a scenario
		  in which data comes from multiple sources with
		  SKUNumbers in a mixed data type format (NVARCHAR).

	Metadata columns:
		◦ The DataSource, LoadedAt and OperationType are added.		  
*/



IF OBJECT_ID('dbo.DimProduct', 'U') IS NULL
BEGIN
	CREATE TABLE dbo.DimProduct
	(
		ProductID INT IDENTITY(1, 1) PRIMARY KEY
		,SKUNumber INT NOT NULL
		,ProductName NVARCHAR(200) NOT NULL
		,DataSource NVARCHAR(30) NULL
		,LoadedAt DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME()
		,OperationType VARCHAR(10) NULL
	);
END;
GO



-- 4. DimSalesPerson table


--    Self-explanatory columns

IF OBJECT_ID('dbo.DimSalesPerson') IS NULL
BEGIN
	CREATE TABLE dbo.DimSalesPerson
	(
		SalespersonPersonId INT PRIMARY KEY
		,LastName NVARCHAR(100) NOT NULL
		,FullName NVARCHAR(200) NOT NULL
		,DataSource NVARCHAR(30) NULL
		,LoadedAt DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME()
		,OperationType VARCHAR(10) NULL
	)
END;
GO



-------------- -═≡ Create Fact table, foreign keys and index ≡═- --------------


-- 5. FactSales table(Transactional) and inline foreign keys

/*
	◦ Grain: one row per order line (OrderID + OrderLineID)
	◦ I introduce the SalespersonPersonId as Null. The reason
		is that there can be sales records that does not belong
		to any salesperson. Example: Online orders

	◦ I include OrderID and OrderLineID to identify each order line,
	  these columns satisfy the 'Robust enough' condition in requirement 3,
	  so these columns are technical identifiers, added only to support Requirement 3

	◦ Foreign Keys:
		CustomerID → DimCustomer
		SalespersonPersonID → DimSalesPerson
		ProductID → DimProduct
		OrderDateID → DimDate	
*/



IF OBJECT_ID('dbo.FactSales', 'U') IS NULL
BEGIN
	CREATE TABLE dbo.FactSales
	(
		FactSalesID INT IDENTITY(1, 1) PRIMARY KEY
		,OrderID INT NOT NULL
		,OrderLineID INT NOT NULL
		,CustomerID INT NOT NULL
		,SalespersonPersonID INT NULL
		,ProductID INT NOT NULL
		,OrderDateID INT NOT NULL
		,Quantity INT NOT NULL
		,UnitPrice DECIMAL(18, 2) NOT NULL
		,Sales AS (Quantity * UnitPrice)
		,DataSource NVARCHAR(30) NULL
		,LoadedAt DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME()

		,CONSTRAINT FK_FactSales_DimCustomer
			FOREIGN KEY (CustomerID)
			REFERENCES dbo.DimCustomer(CustomerID)
		,CONSTRAINT FK_FactSales_DimSalesperson
			FOREIGN KEY (SalespersonPersonID)
			REFERENCES dbo.DimSalesperson(SalespersonPersonID)
		,CONSTRAINT FK_FactSales_DimProduct
			FOREIGN KEY (ProductID)
			REFERENCES dbo.DimProduct(ProductID)
		,CONSTRAINT FK_FactSales_DimDate
			FOREIGN KEY (OrderDateID)
			REFERENCES dbo.DimDate(DateID)
	)
END;
GO



-- 6. Create index on OrderID and OrderLineID

/*
	◦ I add Indexes on OrderID and OrderLineID for efficient
	  detection of duplicates during incremental loads.

	◦ I avoid index dropping which is suitable for
	  large-scale bulk loads, not for this assignment.
*/

-- Check if there is no existing index on this table, then create it.



IF NOT EXISTS
(
	SELECT 1
	FROM sys.indexes
	WHERE NAME = 'UX_FactSales_OrderLine'
		AND object_id = OBJECT_ID('dbo.FactSales')
)
BEGIN
	-- Non_Clustered index
	CREATE UNIQUE INDEX UX_FactSales_OrderLine ON dbo.FactSales
	(
		OrderID
		,OrderLineID
	);
END;
GO



-- 7. Dimension load tracking table


-- Grain: one row per (DimensionName, BusinessKey)

IF OBJECT_ID('dbo.Dimension_LoadTracker', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Dimension_LoadTracker
    (
        DimensionName  NVARCHAR(50) NOT NULL
        ,BusinessKey    INT          NOT NULL
        ,LoadedAt       DATETIME2    NOT NULL DEFAULT SYSUTCDATETIME()

        CONSTRAINT PK_Dimension_LoadTracker
            PRIMARY KEY (DimensionName, BusinessKey)
    );
END;
GO



-- 8. FactSales load tracking table


-- Grain: one row per order line (OrderID, OrderLineID)

IF OBJECT_ID('dbo.FactSales_LoadTracker', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.FactSales_LoadTracker
    (
        OrderID        INT         NOT NULL
        ,OrderLineID    INT         NOT NULL
        ,LoadedAt       DATETIME2   NOT NULL DEFAULT SYSUTCDATETIME()

        CONSTRAINT PK_FactSales_LoadTracker
            PRIMARY KEY (OrderID, OrderLineID)
    );
END;
GO



-------------------- ░▒▓█ Requirement 2: Initial Load █▓▒░ --------------------

/*
	Objectives:
		◦ Load DimDate with static data within the OrderDate range
		◦ Initial load into dimensions and facts and their trackers

*/

------------------------- -═≡ Static Data Load ≡═- -------------------------


/*
	◦ Static data are data which are not changing at all or change rarely like Date.
	◦ A stored procedure takes the minimum and maximum dates from source DB's order dates.
	◦ The minimum and maximum dates come from the WWI.Sales.Orders OrderDate. 

	◦ I use FORMAT to generate DateID instead of pure calculations. Although it is slow
	  and culture-dependent, it is concise and acceptable for about 1200 lines of Date.
*/



CREATE OR ALTER PROCEDURE [dbo].[usp_LoadDimDate]
(
	@StartDate DATE
	,@EndDate DATE
)
AS
BEGIN
	SET NOCOUNT ON;
	--  Set Language and FirstDayOfWeek
	SET LANGUAGE Swedish;
	SET DATEFIRST 1;-- Monday(in Sweden)

	--  Safety checks
	IF @StartDate IS NULL
		OR @EndDate IS NULL
	BEGIN
		PRINT 'StartDate and EndDate must not be NULL.';

		RETURN;
	END

	IF @EndDate < @StartDate
	BEGIN
		PRINT 'EndDate must be greater than or equal to StartDate.';

		RETURN;
	END

	DECLARE @CurrentDate DATE = @StartDate;

	-- Loop through the date range
	WHILE @CurrentDate <= @EndDate
	BEGIN
		-- Skip the duplicates
		IF NOT EXISTS
		(
			SELECT 1
			FROM [WWI_DW].[dbo].[DimDate]
			WHERE [Date] = @CurrentDate
		)
		BEGIN
			-- Inserts row
			INSERT INTO dbo.DimDate
			(
				DateID
				,[Date]
				,[Year]
				,[Month]
				,[MonthName]
				,[Weekday]
				,WeekdayName
				,[Week]
				,[Day]
				,[Quarter]
				,[QuarterName]
			)
			-- Convert Date data type into integer
			-- Format the DateID as (yyyyMMdd) 
			SELECT
				CONVERT
				(
					INT
					,FORMAT(@CurrentDate, 'yyyyMMdd')
				)										AS DateID
				,@CurrentDate							AS [Date]
				,YEAR(@CurrentDate)						AS [Year]
				,MONTH(@CurrentDate)					AS [Month]
				,DATENAME(MONTH, @CurrentDate)			AS [MonthName]
				,DATEPART(WEEKDAY, @CurrentDate)		AS [WeekDay]
				,DATENAME(WEEKDAY, @CurrentDate)		AS WeekdayName
				,DATEPART(ISO_WEEK, @CurrentDate)		AS [Week]
				,DAY(@CurrentDate)						AS [Day]
				,DATEPART(QUARTER, @CurrentDate)		AS [Quarter]
				,CONCAT(
					'Q'
					,DATEPART(QUARTER, @CurrentDate))	AS QuarterName
		END
		-- Leap forward one day to create increment data
		SET @CurrentDate = DATEADD(DAY, 1, @CurrentDate);
	END

	-- Set the language back to English
	-- Set the rowcount back to on

	SET LANGUAGE US_ENGLISH;
END;
GO



-- 10. Populating DimDate by running sp with min and max parameters

EXEC [WWI_DW].[dbo].usp_LoadDimDate '2013-01-01', '2016-05-31';
GO



-------------------- -═≡ Initial load into dimensions and trackers ≡═ ---------------------

-- All scripts use safeguards or checks to prevent
-- duplicates if the script is accidentally executed twice.



-- 11. Populating DimCustomer


-- Extracts required data for DimCustomer from [WideWorldImporters].[Sales].[Customers]
-- and inserts it into target DimCustomer

INSERT INTO dbo.DimCustomer
(
	CustomerID
	,CustomerName
	,CustomerCategoryName
	,DataSource
	,OperationType
	,LoadedAt
)
SELECT c.CustomerID
	,c.CustomerName
	,cc.CustomerCategoryName
	,'WWI'
	,'INSERT'
	,SYSUTCDATETIME()
FROM WideWorldImporters.Sales.Customers c
LEFT JOIN WideWorldImporters.Sales.CustomerCategories cc
ON c.CustomerCategoryID = cc.CustomerCategoryID
WHERE NOT EXISTS
(
		SELECT 1
		FROM dbo.DimCustomer dc
		WHERE dc.CustomerID = c.CustomerID
);
GO



-- 12. Populating DimCustomer_Tracker


-- Loads data from DimCustomer into the dimension loadTracker table.

INSERT INTO dbo.Dimension_LoadTracker
(
    DimensionName
    ,BusinessKey
)
SELECT
    'DimCustomer'
    ,c.CustomerID
FROM WideWorldImporters.Sales.Customers c;



-- 13. Populating DimProduct


-- Extract required data for DimProduct from [WideWorldImporters].[Warehouse].[StockItems]
-- and inserts it into target DimProduct.

INSERT INTO dbo.DimProduct
(
	SKUNumber
	,ProductName
	,DataSource
	,OperationType
	,LoadedAt
)
SELECT s.StockItemID
	,s.StockItemName
	,'WWI'
	,'INSERT'
	,SYSUTCDATETIME()
FROM WideWorldImporters.Warehouse.StockItems s
-- Prevents duplicates, tracking tables are not needed
WHERE NOT EXISTS
(
		SELECT 1
		FROM dbo.DimProduct dp
		WHERE dp.SKUNumber = s.StockItemID
);
GO



-- 14. Populating DimProduct_Tracker


-- Loads data from DimProduct into the dimension loadTracker table.

INSERT INTO dbo.Dimension_LoadTracker
(
    DimensionName
    ,BusinessKey
)
SELECT
    'DimProduct'
    ,si.StockItemID
FROM WideWorldImporters.Warehouse.StockItems si;



-- 15. Populating DimSalesPerson

/*
	◦ Extracts required data for DimSalesPerson from [WideWorldImporters].[Application].[People]
	  It retrieves whoever labeled as Salesperosn.(IsSalesPerson = 1)
	  and inserts it into target DimSalesPerson. 
	
	◦ There are no FirstName and LastName columns in [Application].[People],
	  only FullName exists. I extract LastName from FullName column.

	◦ The space within the FullName record is not in ASCII Space(CHAR(32)) format but
	  non-breaking space CHAR(160). Therefore I needed to convert it to normal space.
*/



INSERT INTO dbo.DimSalesPerson
(
	SalespersonPersonID
	,LastName
	,FullName
	,DataSource
	,OperationType
	,LoadedAt
)
SELECT
	p.PersonID
	-- Extract LastName from FullName
	,RIGHT(p.FullName
	,CHARINDEX(' '
		,REVERSE(
			REPLACE(
				p.FullName, CHAR(160), ' '))) - 1) AS LastName
	,p.FullName
	,'WWI' AS DataSource
	,'INSERT' AS OperationType
	,SYSUTCDATETIME() AS LoadedAt
FROM WideWorldImporters.[Application].People p
-- Only Salespersons
WHERE p.IsSalesperson = 1
	AND NOT EXISTS
	(
		SELECT 1
		FROM dbo.DimSalesPerson dsp
		WHERE dsp.SalespersonPersonID = p.PersonID
	);
GO



-- 16. Populating DimSalesPerson_Tracker

-- Loads data from DimSalesPerson into the dimension loadTracker table.


INSERT INTO dbo.Dimension_LoadTracker
(
    DimensionName,
    BusinessKey
)
SELECT
    'DimSalesPerson',
    p.PersonID
FROM WideWorldImporters.[Application].People p
WHERE p.IsSalesperson = 1;



-- 17. Populating FactSales

/*
	◦ Each sale is represented by:
		[Orders] contains the 'header' information like customer, salesperson, date
		[OrderLines] contains the 'transactional' details like product, quantity, price.	
	◦ The FactSales table references all four dimensions and contains numeric values only.	
	◦ There may be orders that do not have an assigned salesperson, so Salesperson can be NULL.	
	◦ Sales is the product of (Quantity x UnitPrice)
	
*/



INSERT INTO dbo.FactSales
(
	OrderID
	,OrderlineID
	,CustomerID
	,SalespersonPersonID
	,ProductID
	,OrderDateID
	,Quantity
	,UnitPrice
	,DataSource
	,LoadedAt
)
SELECT o.OrderID
	,ol.OrderLineID
	,o.CustomerID
	,o.SalespersonPersonID
	,ol.StockItemID
	,CONVERT
			(
				INT
				,FORMAT(o.OrderDate, 'yyyyMMdd')
			)
	,ol.Quantity
	,ol.UnitPrice
	,'WWI'
	,Sysutcdatetime()
FROM WideWorldImporters.Sales.Orders o
INNER JOIN WideWorldImporters.Sales.Orderlines ol ON o.OrderID = ol.OrderID
WHERE NOT EXISTS
			(
				SELECT 1
				FROM dbo.FactSales fs
				WHERE fs.OrderID = o.OrderID
					AND fs.OrderLineID = ol.OrderLineID
			);
GO



-- 18. Populating FactSales tracking table

INSERT INTO dbo.FactSales_LoadTracker
(
    OrderID,
    OrderLineID
)
SELECT
    o.OrderID,
    ol.OrderLineID
FROM WideWorldImporters.Sales.Orders o
JOIN WideWorldImporters.Sales.OrderLines ol
    ON o.OrderID = ol.OrderID;
GO



---------------------- ░▒▓█ Requirement 3: Incremental nightly load █▓▒░ ----------------------

/*
	Objective:
		◦ Stored Procedures (incremetal load and tracking tables)
		◦ SQL Server Agent Job ready for nightly run
		
		◦ Nightly run which is mentioned in the requirement 3, needs automation
		  which is achieved by Stored procedure's reusability and easy scheduling.
	
	“This part should be robust enough to work even if it is not run every
	night, for example if it is executed every three days or once a week.”

		◦ I designed this part state-based, not time-based. i.e. detection of a
		  new row shouldn't rely on date comparison, but the OrderId and
		  OrderLineId that are unique and via the filter (WHERE NOT EXISTS...).
		  So if it was run twice, no duplicates are created.

	“If necessary, you may freely create separate tables to track
	 which data already exists in WWI_DW to avoid duplicates.”

		◦ I've already created separate tracking tables
		  to track which data already exists in WWI_DW.		  
*/


-------------- -═≡ Stored Procedures (incremetal load and tracking tables) ≡═- --------------

/*
    ◦ All fact and dimension tables are running nightly to
      check new data, except the static data like dimDate.
   
    ◦ I've avoided using any triggers to prevent difficult
	  debugging, scattered/hidden logic and performance issues.

	◦ Dimension_LoadTracker is populated during historical loads on all dimensions and facts

*/



-- 19. LoadDimCustomer_Incremental stored procedure

CREATE OR ALTER PROCEDURE dbo.usp_LoadDimCustomer_Incremental
AS
BEGIN
	SET NOCOUNT ON;

	INSERT INTO dbo.DimCustomer
	(
		CustomerID
		,CustomerName
		,CustomerCategoryName
		,DataSource
		,OperationType
		,LoadedAt
	)
	SELECT c.CustomerID
		,c.CustomerName
		,cc.CustomerCategoryName
		,'WWI'
		,'INSERT'
		,SYSUTCDATETIME()
	FROM WideWorldImporters.Sales.Customers c
	LEFT JOIN WideWorldImporters.Sales.CustomerCategories cc
	ON c.CustomerCategoryID = cc.CustomerCategoryID
	WHERE NOT EXISTS
	(
		SELECT 1
		FROM dbo.Dimension_LoadTracker dlt
		WHERE dlt.DimensionName = 'DimCustomer'
			AND dlt.BusinessKey = c.CustomerID
	);

	-- Track newly populated keys for DimCustomer
	INSERT INTO dbo.Dimension_LoadTracker
	(
		DimensionName
		,BusinessKey
	)
	SELECT 'DimCustomer'
		,c.CustomerID
	FROM WideWorldImporters.Sales.Customers c
	WHERE NOT EXISTS
	(
		SELECT 1
		FROM dbo.Dimension_LoadTracker dlt
		WHERE dlt.DimensionName = 'DimCustomer'
			AND dlt.BusinessKey = c.CustomerID
	);
END;
GO



-- 20. LoadDimProduct_Incremental stored procedure

CREATE OR ALTER PROCEDURE dbo.usp_LoadDimProduct_Incremental
AS
BEGIN
	SET NOCOUNT ON;

    INSERT INTO dbo.DimProduct
    (
        ProductID
        ,ProductName
        ,DataSource
        ,OperationType
        ,LoadedAt
    )
    SELECT
        si.StockItemID
        ,si.StockItemName
        ,'WWI'
        ,'INSERT'
        ,SYSUTCDATETIME()
    FROM WideWorldImporters.Warehouse.StockItems si
    WHERE NOT EXISTS
	(
        SELECT 1
        FROM dbo.Dimension_LoadTracker dlt
        WHERE dlt.DimensionName = 'DimProduct'
			AND dlt.BusinessKey = si.StockItemID

    );

	-- Track newly populated keys for DimProduct
	INSERT INTO dbo.Dimension_LoadTracker
	(
		DimensionName
		,BusinessKey
	)
	SELECT 'DimProduct'
		,si.StockItemID
	FROM WideWorldImporters.Warehouse.StockItems si
	WHERE NOT EXISTS
	(
		SELECT 1
		FROM dbo.Dimension_LoadTracker dlt
		WHERE dlt.DimensionName = 'DimProduct'
			AND dlt.BusinessKey = si.StockItemID
	);
END;
GO



-- 21. LoadDimSalesPerson_Incremental stored procedure

CREATE OR ALTER PROCEDURE dbo.usp_LoadDimSalesPerson_Incremental
AS
BEGIN
	SET NOCOUNT ON;

    INSERT INTO dbo.DimSalesPerson
    (
        SalespersonPersonID
        ,FullName
        ,DataSource
        ,OperationType
        ,LoadedAt
    )
    SELECT
        p.PersonID
        ,p.FullName
        ,'WWI'
        ,'INSERT'
        ,SYSUTCDATETIME()
    FROM WideWorldImporters.Application.People p
    WHERE p.IsSalesperson = 1
      AND NOT EXISTS
	  (
          SELECT 1
          FROM dbo.Dimension_LoadTracker dlt
          WHERE dlt.DimensionName = 'DimSalesPerson'
			AND dlt.BusinessKey = p.PersonID
      );


	  -- Track newly populated keys for DimSalesPerson
	INSERT INTO dbo.Dimension_LoadTracker
	(
		DimensionName
		,BusinessKey
	)
	SELECT 'DimSalesPerson'
		,p.PersonID
	FROM WideWorldImporters.[Application].People p
	WHERE NOT EXISTS
	(
		SELECT 1
		FROM dbo.Dimension_LoadTracker dlt
		WHERE dlt.DimensionName = 'DimSalesPerson'
			AND dlt.BusinessKey = p.PersonID
	);
END;
GO



-- 22. LoadFactSales_Incremental stored procedure

CREATE OR ALTER PROCEDURE dbo.usp_LoadFactSales_Incremental
AS
BEGIN
	SET NOCOUNT ON;

    INSERT INTO dbo.FactSales
    (
        OrderID
        ,OrderLineID
        ,CustomerID
        ,SalespersonPersonID
        ,ProductID
        ,OrderDateID
        ,Quantity
        ,UnitPrice
        ,DataSource
        ,LoadedAt
    )
    SELECT
        o.OrderID
        ,ol.OrderLineID
        ,o.CustomerID
        ,o.SalespersonPersonID
        ,ol.StockItemID AS ProductID
        ,CONVERT(INT, FORMAT(o.OrderDate, 'yyyyMMdd')) AS OrderDateID
        ,ol.Quantity
        ,ol.UnitPrice
        ,'WWI' AS DataSource
        ,SYSUTCDATETIME() AS LoadedAt
    FROM WideWorldImporters.Sales.Orders o
    INNER JOIN WideWorldImporters.Sales.OrderLines ol
        ON o.OrderID = ol.OrderID
    WHERE NOT EXISTS
    (
        SELECT 1
		FROM FactSales_LoadTracker flt
        WHERE flt.OrderID = o.OrderID
          AND flt.OrderLineID = ol.OrderLineID
    );


	-- Track newly populated facts from FractSales
	INSERT INTO dbo.FactSales_LoadTracker
	(
	    OrderID,
	    OrderLineID
	)
	SELECT
	    o.OrderID,
	    ol.OrderLineID
	FROM WideWorldImporters.Sales.Orders o
	JOIN WideWorldImporters.Sales.OrderLines ol
	    ON o.OrderID = ol.OrderID
	WHERE NOT EXISTS
	(
	    SELECT 1
	    FROM dbo.FactSales_LoadTracker flt
	    WHERE flt.OrderID = o.OrderID
	      AND flt.OrderLineID = ol.OrderLineID
	);
END;
GO



-- 23. Stored Procedure for nightly run(Append new data)

CREATE OR ALTER PROCEDURE dbo.usp_LoadFactSales_Incremental
AS
BEGIN
	SET NOCOUNT ON;

    INSERT INTO dbo.FactSales
    (
        OrderID
        ,OrderLineID
        ,CustomerID
        ,SalespersonPersonID
        ,ProductID
        ,OrderDateID
        ,Quantity
        ,UnitPrice
        ,DataSource
        ,LoadedAt
    )
    SELECT
        o.OrderID
        ,ol.OrderLineID
        ,o.CustomerID
        ,o.SalespersonPersonID
        ,ol.StockItemID
		,CONVERT
		 (
			INT
			,FORMAT(o.OrderDate, 'yyyyMMdd')
		 )
        ,ol.Quantity
        ,ol.UnitPrice
        ,'WWI'
        ,SYSUTCDATETIME()
    FROM WideWorldImporters.Sales.Orders o
    INNER JOIN WideWorldImporters.Sales.OrderLines ol
        ON o.OrderID = ol.OrderID
    WHERE NOT EXISTS
	(
        SELECT 1
        FROM dbo.FactSales fs
        WHERE fs.OrderID = o.OrderID
          AND fs.OrderLineID = ol.OrderLineID
    );
END;
GO



------------- -═≡ SQL Server Agent Job ready for nightly run ≡═ --------------


-- 24.Change the active DB to msdb for scheduling jobs, alerts, and tasks

USE msdb;
GO



-- 25. Remove existing job with the same name 

IF EXISTS
(
    SELECT 1
    FROM msdb.dbo.sysjobs
    WHERE name = N'Nightly_ETL_For_WWI_DW'
)
BEGIN
    EXEC msdb.dbo.sp_delete_job
        @job_name = N'Nightly_ETL_For_WWI_DW';
END;
GO



-- 26. Create SQL Server Agent Job
-- I use the username to skip any permissions

DECLARE @userName VARCHAR(50) = SUSER_SNAME();

EXEC msdb.dbo.sp_add_job
    @job_name = N'Nightly_ETL_For_WWI_DW',
    @enabled = 1,
    @description = N'Nightly incremental ETL for WWI Data Warehouse (Requirement 3)',
    @owner_login_name = @userName;
GO



-- 27. Add Job Step

EXEC msdb.dbo.sp_add_jobstep
    @job_name = N'Nightly_ETL_For_WWI_DW',
    @step_name = N'Incremental_ETL_Load',
    @subsystem = N'TSQL',
    @database_name = N'WWI_DW',
    @command = N'
        EXEC dbo.usp_LoadDimCustomer_Incremental;
        EXEC dbo.usp_LoadDimProduct_Incremental;
        EXEC dbo.usp_LoadDimSalesPerson_Incremental;
        EXEC dbo.usp_LoadFactSales_Incremental;
    ',
	-- Quit with either success or with failure
    @on_success_action = 1,
    @on_fail_action = 2;
GO



-- 28. Remove existing schedules with this name. It
--     even removes any eventual duplicate schedules.

IF EXISTS
(
    SELECT 1
    FROM msdb.dbo.sysschedules
    WHERE name = N'Nightly_2AM_WWI_DW'
)
BEGIN
    EXEC msdb.dbo.sp_delete_schedule
        @schedule_name = N'Nightly_2AM_WWI_DW';
END;
GO



-- 29. Create Nightly Schedule

EXEC msdb.dbo.sp_add_schedule
    @schedule_name = N'Nightly_2AM_WWI_DW',
    @enabled = 1,
    @freq_type = 4,              -- Daily
    @freq_interval = 1,			 -- Every day
    @active_start_time = 020000; -- 02:00 AM
GO



-- 30. Attach Schedule to Job

DECLARE @schedule_id INT;

SELECT @schedule_id = schedule_id
FROM msdb.dbo.sysschedules
WHERE name = N'Nightly_2AM_WWI_DW';

EXEC msdb.dbo.sp_attach_schedule
    @job_name = N'Nightly_ETL_For_WWI_DW',
    @schedule_id = @schedule_id;
GO



-- 31. Assign Job to Server

EXEC msdb.dbo.sp_add_jobserver
    @job_name = N'Nightly_ETL_For_WWI_DW';
GO
