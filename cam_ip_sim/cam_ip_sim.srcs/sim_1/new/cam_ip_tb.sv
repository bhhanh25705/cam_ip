`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 12/24/2026 02:56:52 PM
// Design Name: 
// Module Name: cam_ip_tb
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

import axi_vip_pkg::*;
import design_1_axi_vip_0_0_pkg::*;

module cam_ip_tb;

    // ??a ch? c? s? và offset các thanh ghi
    localparam xil_axi_ulong BASE = 32'hC0000000;
    localparam bit [31:0] CTRL   = 32'h0;
    localparam bit [31:0] KEY    = 32'h4;
    localparam bit [31:0] STATUS = 32'h8;
    localparam bit [31:0] VECTOR = 32'hC;

    bit aclk = 0;
    bit aresetn = 0;
    xil_axi_prot_t prot = 0;
    int passed = 0;

    // T?o clock 100 MHz, chu k? 10 ns
    always #5ns aclk = ~aclk;

    // Kh?i t?o kh?i c?n ki?m th?
    design_1_wrapper DUT (
        .aclk_0(aclk),
        .aresetn_0(aresetn)
    );

    design_1_axi_vip_0_0_mst_t master_agent;

    // Ghi d? li?u vào thanh ghi qua AXI
    task automatic wr(input bit [31:0] offset,
                      input bit [31:0] data);
        xil_axi_resp_t resp;

        master_agent.AXI4LITE_WRITE_BURST(
            BASE + offset, prot, data, resp
        );

        if (resp !== 2'b00)
            $fatal(1, "AXI WRITE ERROR: offset=%h resp=%h",
                   offset, resp);
    endtask

    // ??c d? li?u t? thanh ghi qua AXI
    task automatic rd(input bit [31:0] offset,
                      output bit [31:0] data);
        xil_axi_resp_t resp;

        master_agent.AXI4LITE_READ_BURST(
            BASE + offset, prot, data, resp
        );

        if (resp !== 2'b00)
            $fatal(1, "AXI READ ERROR: offset=%h resp=%h",
                   offset, resp);
    endtask

    // So sánh giá tr? ??c ???c v?i giá tr? mong mu?n
    task automatic check_reg(input bit [31:0] offset,
                             input bit [31:0] expected);
        bit [31:0] actual;

        rd(offset, actual);

        if (actual !== expected)
            $fatal(1, "FAIL: offset=%h expected=%h actual=%h",
                   offset, expected, actual);
    endtask

    // Ch? CAM x? lý xong
    // STATUS[1] là DONE, STATUS[0] là BUSY
    task automatic wait_done;
        bit [31:0] status_word;

        for (int n = 0; n < 100; n++) begin
            rd(STATUS, status_word);

            if (status_word[1:0] == 2'b10)
                return;
        end

        $fatal(1, "TIMEOUT: CAM did not complete, STATUS=%h",
               status_word);
    endtask

    // Ghi khóa vào ô nh? có ??a ch? idx
    // CTRL[7:4] ch?a ??a ch?, CTRL[3:0] ch?a mã l?nh
    task automatic write_entry(input bit [3:0] idx,
                               input bit [31:0] key);
        wr(KEY, key);
        wr(CTRL, {24'b0, idx, 4'b0001});

        wait_done();

        check_reg(STATUS, 32'h00000002);
    endtask

    // Xóa ô nh? t?i ??a ch? idx
    task automatic delete_entry(input bit [3:0] idx);

        wr(CTRL, {24'b0, idx, 4'b0100});

        wait_done();

        check_reg(STATUS, 32'h00000002);
    endtask

    // Tìm ki?m khóa và ki?m tra k?t qu? tr? v?
    // STATUS[8:5]: ??a ch? kh?p
    // STATUS[4]: MULTI, STATUS[3]: MISS, STATUS[2]: HIT
    // VECTOR[31:16]: các ô nh? h?p l?
    // VECTOR[15:0]: các ô nh? kh?p khóa
    task automatic search_entry(
        input bit [31:0] key,
        input bit [3:0] exp_index,
        input bit exp_hit,
        input bit exp_multi,
        input bit [15:0] exp_valid,
        input bit [15:0] exp_match
    );

        bit [31:0] exp_status;

        wr(KEY, key);
        wr(CTRL, 32'h00000002);

        wait_done();

        // T?o giá tr? STATUS mong mu?n
        exp_status = {
            23'b0,
            exp_index,
            exp_multi,
            !exp_hit,
            exp_hit,
            1'b1,
            1'b0
        };

        check_reg(STATUS, exp_status);
        check_reg(VECTOR, {exp_valid, exp_match});

        $display("SEARCH: key=%h status=%h vector=%h",
                 key, exp_status, {exp_valid, exp_match});
    endtask

    // T?ng b? ??m khi m?t bài ki?m th? thành công
    task automatic pass_case(input string name);
        passed++;
        $display("PASS: %s", name);
    endtask

    // Gi?i h?n th?i gian mô ph?ng ?? tránh b? treo
    initial begin
        #100000ns;
        $fatal(1,
            "GLOBAL TIMEOUT: AXI transaction or testbench stalled");
    end

    initial begin

        // Kh?i t?o AXI VIP ? ch? ?? Master
        master_agent = new(
            "master vip agent",
            DUT.design_1_i.axi_vip_0.inst.IF
        );

        master_agent.start_master();

        // Reset h? th?ng tr??c khi ki?m th?
        #200ns;
        @(negedge aclk);
        aresetn = 1;
        #50ns;

        // TC01: Ki?m tra reset và ??c ghi thanh ghi KEY
        check_reg(CTRL,   32'h0);
        check_reg(KEY,    32'h0);
        check_reg(STATUS, 32'h0);
        check_reg(VECTOR, 32'h0);

        wr(KEY, 32'h12345678);
        check_reg(KEY, 32'h12345678);

        pass_case("TC01 RESET AND KEY READBACK");


        // TC02: Ghi khóa 100 vào ô nh? s? 5
        write_entry(4'd5, 32'h00000064);

        check_reg(VECTOR, 32'h00200000);
        check_reg(CTRL, 32'h0);

        pass_case("TC02 WRITE");


        // TC03: Tìm ki?m khóa v?a ghi t?i ??a ch? 5
        search_entry(
            32'h00000064,
            4'd5,
            1'b1,
            1'b0,
            16'h0020,
            16'h0020
        );

        // Ki?m tra DONE v?n ???c gi? sau nhi?u chu k? clock
        repeat (10) @(posedge aclk);

        check_reg(STATUS, 32'h000000A6);

        pass_case("TC03 SINGLE HIT AND STICKY DONE");


        // TC04: Tìm ki?m khóa không có trong CAM
        search_entry(
            32'h000000FF,
            4'd0,
            1'b0,
            1'b0,
            16'h0020,
            16'h0000
        );

        pass_case("TC04 MISS");


        // TC05: Ghi cùng m?t khóa vào hai ô nh?
        // Khi có nhi?u k?t qu?, ?u tiên ??a ch? nh? nh?t
        write_entry(4'd2, 32'h00000064);

        search_entry(
            32'h00000064,
            4'd2,
            1'b1,
            1'b1,
            16'h0024,
            16'h0024
        );

        pass_case("TC05 MULTI-HIT AND PRIORITY");


        // TC06: Xóa ô nh? s? 2
        // Sau khi xóa, khóa ch? còn kh?p t?i ??a ch? 5
        delete_entry(4'd2);

        check_reg(VECTOR, 32'h00200000);

        search_entry(
            32'h00000064,
            4'd5,
            1'b1,
            1'b0,
            16'h0020,
            16'h0020
        );

        pass_case("TC06 DELETE");


        // TC07: Ki?m tra khóa b?ng 0 t?i ??a ch? 0
        write_entry(4'd0, 32'h0);

        search_entry(
            32'h0,
            4'd0,
            1'b1,
            1'b0,
            16'h0021,
            16'h0001
        );

        pass_case("TC07 ZERO KEY AND INDEX ZERO");


        // TC08: Ki?m tra ô nh? có ??a ch? l?n nh?t
        write_entry(4'd15, 32'h12345678);

        search_entry(
            32'h12345678,
            4'd15,
            1'b1,
            1'b0,
            16'h8021,
            16'h8000
        );

        pass_case("TC08 INDEX 15");


        // TC09: Ghi ?è khóa m?i vào ô nh? s? 5
        write_entry(4'd5, 32'hABCDEF01);

        // Khóa c? không còn kh?p
        search_entry(
            32'h00000064,
            4'd0,
            1'b0,
            1'b0,
            16'h8021,
            16'h0000
        );

        // Tìm ki?m khóa m?i
        search_entry(
            32'hABCDEF01,
            4'd5,
            1'b1,
            1'b0,
            16'h8021,
            16'h0020
        );

        pass_case("TC09 OVERWRITE");


        // TC10: Ki?m tra thanh ghi ch? ??c và l?nh không h?p l?
        // Các thao tác này không làm thay ??i d? li?u
        wr(STATUS, 32'hFFFFFFFF);
        wr(VECTOR, 32'hFFFFFFFF);

        // L?nh sai do kích ho?t WRITE và SEARCH cùng lúc
        wr(CTRL, 32'h00000053);

        check_reg(CTRL,   32'h0);
        check_reg(KEY,    32'hABCDEF01);
        check_reg(STATUS, 32'h000000A6);
        check_reg(VECTOR, 32'h80210020);

        pass_case("TC10 READ-ONLY AND INVALID COMMAND");


        // TC11: Ghi cùng m?t khóa vào toàn b? 16 ô nh?
        for (int i = 0; i < 16; i++)
            write_entry(i[3:0], 32'hA5A5A5A5);

        // Ki?m tra t?t c? 16 ô nh? ??u kh?p
        search_entry(
            32'hA5A5A5A5,
            4'd0,
            1'b1,
            1'b1,
            16'hFFFF,
            16'hFFFF
        );

        pass_case("TC11 ALL 16 ENTRIES MATCH");


        // TC12: Ki?m tra reset b?ng ph?n m?m
        // Reset xóa CAM và tr?ng thái nh?ng gi? nguyên KEY
        // L?nh reset không b?t c? DONE
        wr(CTRL, 32'h00000008);

        repeat (4) @(posedge aclk);

        check_reg(STATUS, 32'h0);
        check_reg(VECTOR, 32'h0);
        check_reg(KEY, 32'hA5A5A5A5);

        // Sau reset, không còn ô nh? nào h?p l?
        search_entry(
            32'hA5A5A5A5,
            4'd0,
            1'b0,
            1'b0,
            16'h0000,
            16'h0000
        );

        pass_case("TC12 SOFTWARE RESET");


        // In k?t qu? t?ng h?p và k?t thúc mô ph?ng
        $display("KET QUA: TAT CA DUNG - %0d/12 AXI TESTS PASSED",
                 passed);

        $finish;

    end

endmodule