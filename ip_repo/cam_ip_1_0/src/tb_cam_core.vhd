library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tb_cam_core is
end tb_cam_core;

architecture Behavioral of tb_cam_core is
    signal clk          : std_logic := '0';
    signal rst_n        : std_logic := '0';
    signal soft_reset   : std_logic := '0';
    signal wr_en        : std_logic := '0';
    signal wr_addr      : std_logic_vector(3 downto 0) := (others => '0');
    signal wr_key       : std_logic_vector(31 downto 0) := (others => '0');
    signal del_en       : std_logic := '0';
    signal del_addr     : std_logic_vector(3 downto 0) := (others => '0');
    signal search_en    : std_logic := '0';
    signal search_key   : std_logic_vector(31 downto 0) := (others => '0');
    signal busy, done, hit, miss, multi_hit : std_logic;
    signal match_index  : std_logic_vector(3 downto 0);
    signal match_vector : std_logic_vector(15 downto 0);
    signal valid_vector : std_logic_vector(15 downto 0);
    signal finished     : boolean := false;
begin
    DUT : entity work.cam_core
        port map (
            clk => clk, rst_n => rst_n, soft_reset => soft_reset,
            wr_en => wr_en, wr_addr => wr_addr, wr_key => wr_key,
            del_en => del_en, del_addr => del_addr,
            search_en => search_en, search_key => search_key,
            busy => busy, done => done, hit => hit, miss => miss,
            multi_hit => multi_hit, match_index => match_index,
            match_vector => match_vector, valid_vector => valid_vector
        );

    -- Xung nhip 100 MHz, chu ky 10 ns
    clock_process : process
    begin
        while not finished loop
            clk <= '0'; wait for 5 ns;
            clk <= '1'; wait for 5 ns;
        end loop;
        wait;
    end process;

    stim_proc : process
        procedure write_entry (
            constant addr : in integer;
            constant key  : in std_logic_vector(31 downto 0)
        ) is
        begin
            wait until falling_edge(clk);
            wr_addr <= std_logic_vector(to_unsigned(addr, 4));
            wr_key <= key;
            wr_en <= '1';
            wait until rising_edge(clk);
            wait for 1 ns;
            assert done = '1' and busy = '0'
                report "WRITE FAILED" severity failure;
            wr_en <= '0';
        end procedure;

        procedure search_entry (
            constant key       : in std_logic_vector(31 downto 0);
            constant exp_hit   : in std_logic;
            constant exp_multi : in std_logic;
            constant exp_index : in integer;
            constant exp_match : in std_logic_vector(15 downto 0)
        ) is
            variable accepted_at : time;
        begin
            wait until falling_edge(clk);
            search_key <= key;
            search_en <= '1';

            -- Canh len thu N: chap nhan yeu cau tim kiem.
            wait until rising_edge(clk);
            accepted_at := now;
            wait for 1 ns;
            assert busy = '1' and done = '0'
                report "SEARCH ACCEPT FAILED" severity failure;
            search_en <= '0';

            -- Canh len thu N+1: ket qua da duoc chot vao thanh ghi.
            wait until rising_edge(clk);
            assert now - accepted_at = 10 ns
                report "CLOCK PERIOD FAILED" severity failure;
            wait for 1 ns;
            assert busy = '0' and done = '1'
                report "ONE-CYCLE LATENCY FAILED" severity failure;
            assert hit = exp_hit report "HIT FAILED" severity failure;
            assert miss = (not exp_hit) report "MISS FAILED" severity failure;
            assert multi_hit = exp_multi report "MULTI-HIT FAILED" severity failure;
            assert match_index = std_logic_vector(to_unsigned(exp_index, 4))
                report "MATCH INDEX FAILED" severity failure;
            assert match_vector = exp_match
                report "MATCH VECTOR FAILED" severity failure;
            report "SEARCH PASSED - ONE CLOCK CYCLE (10 ns)" severity note;
        end procedure;

        procedure delete_entry(constant addr : in integer) is
        begin
            wait until falling_edge(clk);
            del_addr <= std_logic_vector(to_unsigned(addr, 4));
            del_en <= '1';
            wait until rising_edge(clk);
            wait for 1 ns;
            assert done = '1' and busy = '0'
                report "DELETE FAILED" severity failure;
            del_en <= '0';
        end procedure;
    begin
        -- TC01: Reset phan cung va kiem tra bo nho rong.
        rst_n <= '0';
        wait for 30 ns;
        assert valid_vector = x"0000" and match_vector = x"0000"
            and hit = '0' and miss = '0' and multi_hit = '0'
            and busy = '0' and done = '0'
            report "RESET FAILED" severity failure;
        rst_n <= '1';
        report "TC01 RESET PASSED" severity note;

        -- TC02: Ghi khoa 100 tai dia chi 5.
        write_entry(5, x"00000064");
        assert valid_vector = x"0020" report "VALID VECTOR FAILED" severity failure;
        report "TC02 WRITE PASSED" severity note;

        -- TC03: Tim thay mot o nho khop.
        search_entry(x"00000064", '1', '0', 5, x"0020");
        report "TC03 SINGLE HIT PASSED" severity note;

        -- TC04: Khong tim thay khoa.
        search_entry(x"000000FF", '0', '0', 0, x"0000");
        report "TC04 MISS PASSED" severity note;

        -- TC05: Khoa trung nhau va uu tien dia chi nho nhat.
        write_entry(2, x"00000064");
        search_entry(x"00000064", '1', '1', 2, x"0024");
        report "TC05 MULTI-HIT PASSED" severity note;

        -- TC06: Xoa logic o nho.
        delete_entry(2);
        assert valid_vector = x"0020" report "DELETE VALID FAILED" severity failure;
        search_entry(x"00000064", '1', '0', 5, x"0020");
        report "TC06 DELETE PASSED" severity note;

        -- TC07: Khoa bang 0 tai dia chi 0, bo qua cac o khong hop le.
        write_entry(0, x"00000000");
        search_entry(x"00000000", '1', '0', 0, x"0001");
        report "TC07 ZERO KEY PASSED" severity note;

        -- TC08: Kiem tra dia chi lon nhat.
        write_entry(15, x"12345678");
        search_entry(x"12345678", '1', '0', 15, x"8000");
        report "TC08 INDEX 15 PASSED" severity note;

        -- TC09: Ghi de len o nho da ton tai.
        write_entry(5, x"ABCDEF01");
        search_entry(x"00000064", '0', '0', 0, x"0000");
        search_entry(x"ABCDEF01", '1', '0', 5, x"0020");
        report "TC09 OVERWRITE PASSED" severity note;

        -- TC10: Reset bang phan mem. Loi CAM xoa DONE khi reset.
        wait until falling_edge(clk);
        soft_reset <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        soft_reset <= '0';
        assert valid_vector = x"0000" and match_vector = x"0000"
            and busy = '0' and done = '0' and hit = '0' and miss = '0'
            and multi_hit = '0' and match_index = "0000"
            report "SOFTWARE RESET FAILED" severity failure;
        search_entry(x"00000000", '0', '0', 0, x"0000");
        report "TC10 SOFTWARE RESET PASSED" severity note;

        report "ALL CAM CORE TESTS PASSED" severity note;
        finished <= true;
        wait;
    end process;
end Behavioral;
