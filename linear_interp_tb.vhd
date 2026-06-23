--------------------------------------------------------------------------------
-- File        : linear_interp_tb.vhd
-- Author      : Adam Taylor
-- Description : Self-checking test bench for the linear_interp core.
--
--               A set of directed stimulus vectors is applied to the unit under
--               test.  Each vector exercises a specific behaviour : zero weight,
--               half weight, near-unity weight, descending end-points (negative
--               delta) and negative sample values.  An independent integer
--               reference model, using floor division to match the core's
--               arithmetic right shift, predicts the expected result.  Any
--               mismatch is reported as an error and counted.
--
-- Standard    : IEEE-1076-2008
--------------------------------------------------------------------------------

LIBRARY ieee;
USE ieee.std_logic_1164.ALL;
USE ieee.numeric_std.ALL;

LIBRARY std;
USE std.env.ALL;

ENTITY linear_interp_tb IS
END ENTITY linear_interp_tb;

ARCHITECTURE bench OF linear_interp_tb IS

  -- Generic settings used to elaborate the unit under test.
  CONSTANT c_data_width : NATURAL := 16;
  CONSTANT c_frac_width : NATURAL := 8;

  -- Clock period for the simulation.
  CONSTANT c_clk_period : TIME := 10 ns;

  -- Divisor implied by the fractional binary point.
  CONSTANT c_frac_scale : NATURAL := 2 ** c_frac_width;

  -- Test bench to unit under test signals.
  SIGNAL s_clk    : std_logic := '0';
  SIGNAL s_rstn   : std_logic := '0';
  SIGNAL s_valid  : std_logic := '0';
  SIGNAL s_y0     : signed(c_data_width - 1 DOWNTO 0) := (OTHERS => '0');
  SIGNAL s_y1     : signed(c_data_width - 1 DOWNTO 0) := (OTHERS => '0');
  SIGNAL s_frac   : unsigned(c_frac_width - 1 DOWNTO 0) := (OTHERS => '0');
  SIGNAL s_ovalid : std_logic;
  SIGNAL s_result : signed(c_data_width - 1 DOWNTO 0);

  -- Flag used to terminate the free-running clock at end of test.
  SIGNAL s_sim_done : BOOLEAN := FALSE;

  -- A single directed stimulus / expected-result vector.
  TYPE t_vector_type IS RECORD
    y0   : INTEGER;
    y1   : INTEGER;
    frac : INTEGER;
  END RECORD;

  TYPE t_vector_array IS ARRAY (NATURAL RANGE <>) OF t_vector_type;

  -- Directed test vectors : (y0, y1, frac).
  CONSTANT c_vectors : t_vector_array := (
    (     0,    100,   0),   -- zero weight, expect y0
    (     0,    100, 128),   -- half weight, expect midpoint
    (     0,    100, 255),   -- near-unity weight, expect just below y1
    (   100,      0, 128),   -- descending, half weight
    (   -50,     50, 128),   -- spans zero, half weight
    (  -100,    -20,  64),   -- both negative, quarter weight
    (    10,    -10, 200),   -- negative delta, floor rounding case
    ( 32000, -32000, 200),   -- near full-scale span
    ( -32768,  32767, 255)   -- full negative to positive
  );

  -- Reference model : floor division matching an arithmetic right shift.
  FUNCTION f_floor_div (numer : INTEGER; denom : INTEGER) RETURN INTEGER IS
    VARIABLE v_quot : INTEGER;
  BEGIN
    IF numer >= 0 THEN
      v_quot := numer / denom;
    ELSE
      v_quot := -(((-numer) + denom - 1) / denom);
    END IF;
    RETURN v_quot;
  END FUNCTION f_floor_div;

  -- Reference model : expected interpolated result for a stimulus vector.
  FUNCTION f_expected (vec : t_vector_type) RETURN INTEGER IS
  BEGIN
    RETURN vec.y0 + f_floor_div((vec.y1 - vec.y0) * vec.frac, c_frac_scale);
  END FUNCTION f_expected;

BEGIN

  -- Free-running simulation clock.
  s_clk <= NOT s_clk AFTER c_clk_period / 2 WHEN NOT s_sim_done ELSE '0';

  -- Unit under test.
  i_dut : ENTITY work.linear_interp
    GENERIC MAP (
      g_data_width => c_data_width,
      g_frac_width => c_frac_width
    )
    PORT MAP (
      i_clk    => s_clk,
      i_rstn   => s_rstn,
      i_valid  => s_valid,
      i_y0     => s_y0,
      i_y1     => s_y1,
      i_frac   => s_frac,
      o_valid  => s_ovalid,
      o_result => s_result
    );

  -- Stimulus and self-checking.  Each vector is applied for a single clock with
  -- i_valid asserted, then the process waits for the corresponding o_valid and
  -- compares the result against the integer reference model.
  p_stimulus : PROCESS
    VARIABLE v_errors   : NATURAL := 0;
    VARIABLE v_expected : INTEGER;
    VARIABLE v_actual   : INTEGER;
  BEGIN

    -- Apply and release the asynchronous reset.
    s_rstn  <= '0';
    s_valid <= '0';
    s_y0    <= (OTHERS => '0');
    s_y1    <= (OTHERS => '0');
    s_frac  <= (OTHERS => '0');
    WAIT FOR 4 * c_clk_period;
    WAIT UNTIL falling_edge(s_clk);
    s_rstn  <= '1';
    WAIT UNTIL falling_edge(s_clk);

    -- Loop over every directed vector.
    FOR i IN c_vectors'RANGE LOOP

      -- Drive a single valid transaction.
      s_y0    <= to_signed(c_vectors(i).y0, c_data_width);
      s_y1    <= to_signed(c_vectors(i).y1, c_data_width);
      s_frac  <= to_unsigned(c_vectors(i).frac, c_frac_width);
      s_valid <= '1';
      WAIT UNTIL falling_edge(s_clk);
      s_valid <= '0';

      -- Wait for the pipelined result to emerge.
      WAIT UNTIL s_ovalid = '1';

      -- Compare against the reference model.
      v_expected := f_expected(c_vectors(i));
      v_actual   := to_integer(s_result);
      IF v_actual /= v_expected THEN
        v_errors := v_errors + 1;
        REPORT "Vector " & INTEGER'image(i) &
               " mismatch : expected " & INTEGER'image(v_expected) &
               " got " & INTEGER'image(v_actual)
          SEVERITY error;
      ELSE
        REPORT "Vector " & INTEGER'image(i) &
               " passed : result = " & INTEGER'image(v_actual)
          SEVERITY note;
      END IF;

      WAIT UNTIL falling_edge(s_clk);

    END LOOP;

    -- Final result summary.
    IF v_errors = 0 THEN
      REPORT "TEST PASSED : all vectors matched the reference model."
        SEVERITY note;
    ELSE
      REPORT "TEST FAILED : " & INTEGER'image(v_errors) & " mismatch(es)."
        SEVERITY error;
    END IF;

    s_sim_done <= TRUE;
    WAIT FOR c_clk_period;
    finish;

  END PROCESS p_stimulus;

END ARCHITECTURE bench;
