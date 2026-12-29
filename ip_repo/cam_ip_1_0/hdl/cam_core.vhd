----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/24/2026 01:48:52 PM
-- Design Name: 
-- Module Name: cam_core - Behavioral
-- Project Name: 
-- Target Devices: 
-- Tool Versions: 
-- Description: 
-- 
-- Dependencies: 
-- 
-- Revision:
-- Revision 0.01 - File Created
-- Additional Comments:
-- 
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity cam_core is
    port (
        clk          : in  std_logic;
        rst_n        : in  std_logic;
        soft_reset   : in  std_logic;

        wr_en        : in  std_logic;
        wr_addr      : in  std_logic_vector(3 downto 0);
        wr_key       : in  std_logic_vector(31 downto 0);

        del_en       : in  std_logic;
        del_addr     : in  std_logic_vector(3 downto 0);

        search_en    : in  std_logic;
        search_key   : in  std_logic_vector(31 downto 0);

        busy         : out std_logic;
        done         : out std_logic;
        hit          : out std_logic;
        miss         : out std_logic;
        multi_hit    : out std_logic;
        match_index  : out std_logic_vector(3 downto 0);
        match_vector : out std_logic_vector(15 downto 0);
        valid_vector : out std_logic_vector(15 downto 0)
    );
end cam_core;

architecture Behavioral of cam_core is
    -- 16 entries, 32 bits per entry
    type cam_array is array (0 to 15) of
        std_logic_vector(31 downto 0);
    signal memory : cam_array := (others => (others => '0'));
    signal valid_reg : std_logic_vector(15 downto 0)
        := (others => '0');
    signal search_key_reg : std_logic_vector(31 downto 0)
        := (others => '0');

    signal equality_vector : std_logic_vector(15 downto 0);
    signal match_comb      : std_logic_vector(15 downto 0);
    signal busy_reg        : std_logic := '0';
begin
    busy <= busy_reg;
    valid_vector <= valid_reg;

    -- 16 parallel equality comparators
    GEN_COMPARE : for i in 0 to 15 generate
        equality_vector(i) <= '1'
            when memory(i) = search_key_reg else '0';
    end generate GEN_COMPARE;

    match_comb <= equality_vector and valid_reg;

    -- Memory, control and registered search results
    process(clk)
        variable found     : std_logic;
        variable multi     : std_logic;
        variable first_idx : integer range 0 to 15;
    begin
        if rising_edge(clk) then
            done <= '0';

            -- Hardware reset (synchronous, active low)
            if rst_n = '0' then
                memory         <= (others => (others => '0'));
                valid_reg      <= (others => '0');
                search_key_reg <= (others => '0');
                busy_reg       <= '0';
                hit            <= '0';
                miss           <= '0';
                multi_hit      <= '0';
                match_index    <= (others => '0');
                match_vector   <= (others => '0');

            -- Complete search at clock N+1; ignore new commands
            elsif busy_reg = '1' then
                found     := '0';
                multi     := '0';
                first_idx := 0;

                -- Lowest matching index has priority
                for i in 0 to 15 loop
                    if match_comb(i) = '1' then
                        if found = '0' then
                            first_idx := i;
                            found := '1';
                        else
                            multi := '1';
                        end if;
                    end if;
                end loop;

                match_vector <= match_comb;
                match_index  <= std_logic_vector(to_unsigned(first_idx, 4));
                hit          <= found;
                miss         <= not found;
                multi_hit    <= multi;
                busy_reg     <= '0';
                done         <= '1';

            -- Software reset
            elsif soft_reset = '1' and wr_en = '0'
                and del_en = '0' and search_en = '0' then
                memory         <= (others => (others => '0'));
                valid_reg      <= (others => '0');
                search_key_reg <= (others => '0');
                busy_reg       <= '0';
                hit            <= '0';
                miss           <= '0';
                multi_hit      <= '0';
                match_index    <= (others => '0');
                match_vector   <= (others => '0');

            -- Write an entry
            elsif wr_en = '1' and del_en = '0'
                and search_en = '0' and soft_reset = '0' then
                memory(to_integer(unsigned(wr_addr))) <= wr_key;
                valid_reg(to_integer(unsigned(wr_addr))) <= '1';
                hit          <= '0';
                miss         <= '0';
                multi_hit    <= '0';
                match_index  <= (others => '0');
                match_vector <= (others => '0');
                done         <= '1';

            -- Logical delete
            elsif del_en = '1' and wr_en = '0'
                and search_en = '0' and soft_reset = '0' then
                valid_reg(to_integer(unsigned(del_addr))) <= '0';
                hit          <= '0';
                miss         <= '0';
                multi_hit    <= '0';
                match_index  <= (others => '0');
                match_vector <= (others => '0');
                done         <= '1';

            -- Accept search at clock N
            elsif search_en = '1' and wr_en = '0'
                and del_en = '0' and soft_reset = '0' then
                search_key_reg <= search_key;
                busy_reg       <= '1';
                hit            <= '0';
                miss           <= '0';
                multi_hit      <= '0';
                match_index    <= (others => '0');
                match_vector   <= (others => '0');
            end if;
        end if;
    end process;
end Behavioral;

