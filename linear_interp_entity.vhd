--------------------------------------------------------------------------------
-- File        : linear_interp_entity.vhd
-- Author      : Adam Taylor
-- Description : Synthesisable linear interpolation core.
--
--               For two end-point samples y0 and y1 and a fractional weight
--               'frac' in the range [0.0, 1.0), the core returns the linearly
--               interpolated value:
--
--                   result = y0 + (y1 - y0) * frac
--
--               'frac' is an unsigned fixed-point fraction with an implied
--               binary point above its most significant bit, i.e. its value is
--               i_frac / 2**g_frac_width.  When i_frac = 0 the result equals
--               y0; as i_frac approaches its maximum the result approaches y1.
--
--               The data path is two pipeline stages deep.  A result is flagged
--               valid 'o_valid' two clocks after the corresponding input is
--               presented with 'i_valid' asserted.
--
-- Standard    : IEEE-1076-2002
--------------------------------------------------------------------------------

LIBRARY ieee;
USE ieee.std_logic_1164.ALL;
USE ieee.numeric_std.ALL;

ENTITY linear_interp IS
  GENERIC (
    -- Width of the sample data path in bits.
    g_data_width : NATURAL := 16;
    -- Width of the fractional interpolation weight in bits.
    g_frac_width : NATURAL := 8
  );
  PORT (
    -- Clock and active-low asynchronous reset.
    i_clk    : IN  std_logic;
    i_rstn   : IN  std_logic;
    -- Input sample interface.
    i_valid  : IN  std_logic;
    i_y0     : IN  signed(g_data_width - 1 DOWNTO 0);
    i_y1     : IN  signed(g_data_width - 1 DOWNTO 0);
    i_frac   : IN  unsigned(g_frac_width - 1 DOWNTO 0);
    -- Interpolated result interface.
    o_valid  : OUT std_logic;
    o_result : OUT signed(g_data_width - 1 DOWNTO 0)
  );
END ENTITY linear_interp;

ARCHITECTURE rtl OF linear_interp IS

  -- A signed delta (y1 - y0) requires one extra bit over the data width.
  CONSTANT c_delta_width : NATURAL := g_data_width + 1;

  -- Stage 1 registers : difference of the end-points and retained operands.
  SIGNAL s_delta_d1 : signed(c_delta_width - 1 DOWNTO 0);
  SIGNAL s_y0_d1    : signed(g_data_width - 1 DOWNTO 0);
  SIGNAL s_frac_d1  : unsigned(g_frac_width - 1 DOWNTO 0);
  SIGNAL s_valid_d1 : std_logic;

BEGIN

  -- Single sequential process implementing the two-stage data path.  Stage 1
  -- forms the signed end-point difference; stage 2 scales that difference by
  -- the fractional weight and adds it to the lower end-point y0.
  p_interp : PROCESS (i_clk, i_rstn)
    -- Fractional weight extended to a non-negative signed value for the multiply.
    VARIABLE v_frac_s  : signed(g_frac_width DOWNTO 0);
    -- Product of the signed delta and the signed fractional weight.
    VARIABLE v_product : signed(c_delta_width + g_frac_width DOWNTO 0);
    -- Product rescaled by the implied binary point of the fractional weight.
    VARIABLE v_scaled  : signed(c_delta_width - 1 DOWNTO 0);
    -- Interpolated sum y0 + scaled-delta, held one bit wider to spot overflow.
    VARIABLE v_sum     : signed(c_delta_width - 1 DOWNTO 0);
  BEGIN
    IF i_rstn = '0' THEN
      s_delta_d1 <= (OTHERS => '0');
      s_y0_d1    <= (OTHERS => '0');
      s_frac_d1  <= (OTHERS => '0');
      s_valid_d1 <= '0';
      o_result   <= (OTHERS => '0');
      o_valid    <= '0';
    ELSIF rising_edge(i_clk) THEN

      -- Stage 1 : register the operands and the end-point difference.
      s_delta_d1 <= resize(i_y1, c_delta_width) - resize(i_y0, c_delta_width);
      s_y0_d1    <= i_y0;
      s_frac_d1  <= i_frac;
      s_valid_d1 <= i_valid;

      -- Stage 2 : scale the difference by the fraction and offset by y0.
      v_frac_s  := signed(resize(s_frac_d1, g_frac_width + 1));
      v_product := s_delta_d1 * v_frac_s;
      v_scaled  := resize(shift_right(v_product, g_frac_width), c_delta_width);
      v_sum     := resize(s_y0_d1, c_delta_width) + v_scaled;
      o_result  <= resize(v_sum, g_data_width);
      o_valid   <= s_valid_d1;

    END IF;
  END PROCESS p_interp;

END ARCHITECTURE rtl;
