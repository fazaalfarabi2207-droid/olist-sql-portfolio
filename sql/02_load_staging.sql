/* =============================================================================
   Script 02 : Load the 9 CSV files into the staging tables (BULK INSERT)
   -----------------------------------------------------------------------------
   BEFORE YOU RUN
   1. Set @DataPath below to the folder that contains the 9 Olist CSV files.
      The path is read by the SQL Server SERVICE, not by SSMS. Folders inside
      C:\Users\<you>\Downloads are usually NOT readable by that service, so the
      recommended location is a plain folder such as C:\olist_data\
      (see HOW_TO_RUN.md, step 3).
   2. File names must be exactly as downloaded from Kaggle.

   What the script does
   - Empties each staging table, runs BULK INSERT with RFC-4180 CSV parsing
     (FORMAT = 'CSV', handles quoted fields, commas and line breaks inside
     review comments), UTF-8 code page, and skips the header row.
   - MAXERRORS = 0: one bad row stops that file instead of being silently skipped.
   - Compares loaded rows with the expected row count of the original dataset
     and shows a status table at the end.

   Row terminators: most files end lines with LF (0x0a). In the copy used for
   this project the reviews file and the translation file use Windows CRLF
   (0x0d0a). If a file fails with "invalid column value" or loads a different
   row count, swap its terminator in the @files table (0x0a <-> 0x0d0a).
   Any leftover carriage return is removed again in script 04.
============================================================================= */

USE OlistEcommerce;
GO

SET NOCOUNT ON;

/* >>> CHANGE THIS PATH IF NEEDED (keep the trailing backslash) <<< */
DECLARE @DataPath NVARCHAR(400) = N'C:\olist_data\';

IF RIGHT(@DataPath, 1) <> N'\' SET @DataPath += N'\';

DECLARE @files TABLE (
    load_order      INT           NOT NULL PRIMARY KEY,
    target_table    NVARCHAR(128) NOT NULL,
    file_name       NVARCHAR(200) NOT NULL,
    row_terminator  VARCHAR(10)   NOT NULL,
    expected_rows   INT           NOT NULL
);

INSERT INTO @files (load_order, target_table, file_name, row_terminator, expected_rows)
VALUES
    (1, N'stg.customers',                    N'olist_customers_dataset.csv',            '0x0a',     99441),
    (2, N'stg.sellers',                      N'olist_sellers_dataset.csv',              '0x0a',      3095),
    (3, N'stg.product_category_translation', N'product_category_name_translation.csv',  '0x0d0a',      71),
    (4, N'stg.products',                     N'olist_products_dataset.csv',             '0x0a',     32951),
    (5, N'stg.orders',                       N'olist_orders_dataset.csv',               '0x0a',     99441),
    (6, N'stg.order_items',                  N'olist_order_items_dataset.csv',          '0x0a',    112650),
    (7, N'stg.order_payments',               N'olist_order_payments_dataset.csv',       '0x0a',    103886),
    (8, N'stg.order_reviews',                N'olist_order_reviews_dataset.csv',        '0x0d0a',   99224),
    (9, N'stg.geolocation',                  N'olist_geolocation_dataset.csv',          '0x0a',   1000163);

DECLARE @log TABLE (
    load_order     INT,
    target_table   NVARCHAR(128),
    file_name      NVARCHAR(200),
    expected_rows  INT,
    loaded_rows    INT,
    seconds        INT,
    status         NVARCHAR(20),
    error_message  NVARCHAR(2000)
);

DECLARE @i INT = 1, @max INT = (SELECT MAX(load_order) FROM @files);
DECLARE @table NVARCHAR(128), @file NVARCHAR(200), @rt VARCHAR(10), @expected INT;
DECLARE @sql NVARCHAR(MAX), @count INT, @started DATETIME2;

WHILE @i <= @max
BEGIN
    SELECT @table = target_table, @file = file_name, @rt = row_terminator, @expected = expected_rows
    FROM @files WHERE load_order = @i;

    SET @started = SYSDATETIME();
    SET @count = NULL;

    BEGIN TRY
        SET @sql = N'TRUNCATE TABLE ' + @table + N';';
        EXEC sys.sp_executesql @sql;

        SET @sql = N'BULK INSERT ' + @table + N'
            FROM ''' + REPLACE(@DataPath + @file, N'''', N'''''') + N'''
            WITH (
                FORMAT          = ''CSV'',
                FIRSTROW        = 2,
                FIELDTERMINATOR = '','',
                FIELDQUOTE      = ''"'',
                ROWTERMINATOR   = ''' + @rt + N''',
                CODEPAGE        = ''65001'',
                MAXERRORS       = 0,
                TABLOCK
            );';
        EXEC sys.sp_executesql @sql;

        SET @sql = N'SELECT @c = COUNT(*) FROM ' + @table + N';';
        EXEC sys.sp_executesql @sql, N'@c INT OUTPUT', @c = @count OUTPUT;

        INSERT INTO @log
        VALUES (@i, @table, @file, @expected, @count, DATEDIFF(SECOND, @started, SYSDATETIME()),
                CASE WHEN @count = @expected THEN N'OK' ELSE N'ROW MISMATCH' END, NULL);
    END TRY
    BEGIN CATCH
        INSERT INTO @log
        VALUES (@i, @table, @file, @expected, @count, DATEDIFF(SECOND, @started, SYSDATETIME()),
                N'FAILED', CONCAT(N'Msg ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
    END CATCH;

    PRINT CONCAT(N'[', @i, N'/', @max, N'] ', @file, N' -> ', @table, N' : ',
                 COALESCE(CAST(@count AS NVARCHAR(20)), N'-'), N' rows');
    SET @i += 1;
END;

/* Status per file. Every row should say OK before you continue to script 03. */
SELECT load_order, file_name, target_table, expected_rows, loaded_rows, seconds, status, error_message
FROM @log
ORDER BY load_order;

IF EXISTS (SELECT 1 FROM @log WHERE status <> N'OK')
    RAISERROR(N'At least one file did not load correctly. Read the error_message column and HOW_TO_RUN.md (Troubleshooting).', 16, 1);
ELSE
    PRINT N'All 9 files loaded with the expected row counts. Continue with script 03.';
GO
