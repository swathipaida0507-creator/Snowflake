CREATE OR REPLACE PROCEDURE PR_POPULATE_GRATUITY_DEPTNO(p_deptno NUMBER)
RETURNS ARRAY
LANGUAGE SQL
EXECUTE AS OWNER
AS
$$
DECLARE
    -- 1. Cursor Specification
    c1 CURSOR FOR SELECT empno, ename, hiredate, dor, sal, comm FROM emp WHERE deptno = :p_deptno;
    
    -- Processing Scalar Variables
    v_empno INTEGER;
    v_ename VARCHAR;
    v_hiredate DATE;
    v_dor DATE;
    v_sal NUMBER;
    v_comm NUMBER;
    v_exp_years NUMBER;
    v_gratuity NUMBER;
    v_message VARCHAR;
    
    -- 2. Custom User-Defined Exception Declaration
    -- Rules state salaries under 25,000 with null commission fail compliance check
    exp_sal_compliance EXCEPTION(-20002, 'Salary falls below baseline compliance standard.');
    
    -- Array tracking diagnostic block 
    v_debug_logs ARRAY;
BEGIN
    -- Initialize the empty tracking array
    v_debug_logs := ARRAY_CONSTRUCT();
    
    v_debug_logs := ARRAY_APPEND(v_debug_logs, OBJECT_CONSTRUCT(
        'event', 'start_of_procedure',
        'p_deptno', :p_deptno
    ));

    -- Initialize cursor query cache layers
    OPEN c1;
    
    FOR i IN c1 LOOP
        -- Map cursor fields to execution workspace parameters using dot notation
        v_empno    := i.empno;
        v_ename    := i.ename;
        v_hiredate := i.hiredate;
        v_dor      := i.dor;
        v_sal      := i.sal;
        v_comm     := i.comm;
        
        -- Custom Business Validation Check
        IF (:v_sal < 25000 AND :v_comm IS NULL) THEN
            RAISE exp_sal_compliance;
        END IF;
        
        -- Process operational time windows
        v_exp_years := DATEDIFF('year', v_hiredate, v_dor);
        
        IF (v_dor IS NOT NULL AND v_exp_years >= 5) THEN
            v_gratuity := ROUND((v_sal * 15 * v_exp_years) / 26);
            v_message := CONCAT('Gratuity processed for employee: ', v_ename);
            
            UPDATE emp 
            SET gratuity = :v_gratuity 
            WHERE empno = :v_empno;
            
            v_debug_logs := ARRAY_APPEND(v_debug_logs, OBJECT_CONSTRUCT(
                'status', 'Gratuity updated',
                'v_empno', v_empno,
                'v_gratuity', v_gratuity,
                'message', v_message
            ));
        ELSE
            IF (v_dor IS NULL) THEN
                v_message := 'Employee is not resigned';
            ELSE
                v_message := 'Employee experience is less than 5 years';
            END IF;
            
            v_debug_logs := ARRAY_APPEND(v_debug_logs, OBJECT_CONSTRUCT(
                'status', 'Gratuity not updated',
                'v_empno', v_empno,
                'reason', v_message
            ));
        END IF;
        
    END LOOP;
    
    CLOSE c1;
    RETURN v_debug_logs;

EXCEPTION
    -- Catch custom business violations raised explicitly via code logic
    WHEN exp_sal_compliance THEN
        CLOSE c1; -- Ensure pointer memory structure safely releases on fault
        LET error_payload_custom VARCHAR := CONCAT('User Exception: ', SQLCODE, ' | ', SQLERRM);
        v_debug_logs := ARRAY_APPEND(v_debug_logs, OBJECT_CONSTRUCT('critical_abort', :error_payload_custom));
        RETURN v_debug_logs;

    -- Catch assignment or conversion failures (e.g. data type mismatches)
    WHEN EXPRESSION_ERROR THEN
        IF (IS_CURSOR_UNBOUND('c1') = FALSE) THEN CLOSE c1; END IF;
        LET error_payload_expr VARCHAR := CONCAT('Data Mismatch Error: ', SQLCODE, ' | ', SQLERRM);
        v_debug_logs := ARRAY_APPEND(v_debug_logs, OBJECT_CONSTRUCT('system_abort', :error_payload_expr));
        RETURN v_debug_logs;

    -- Catch invalid identifier references or failed modifications
    WHEN STATEMENT_ERROR THEN
        LET error_payload_stmt VARCHAR := CONCAT('SQL Execution Error: ', SQLCODE, ' | ', SQLERRM);
        v_debug_logs := ARRAY_APPEND(v_debug_logs, OBJECT_CONSTRUCT('statement_abort', :error_payload_stmt));
        RETURN v_debug_logs;

    -- Fallback handler for untracked database failure channels
    WHEN OTHER THEN
        LET error_payload_generic VARCHAR := CONCAT('Uncaught Platform Error: ', SQLCODE, ' | ', SQLERRM);
        v_debug_logs := ARRAY_APPEND(v_debug_logs, OBJECT_CONSTRUCT('generic_abort', :error_payload_generic));
        RETURN v_debug_logs;
END;
$$;