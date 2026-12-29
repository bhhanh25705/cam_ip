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

    // Dia chi co so va do lech dia chi cac thanh ghi
    localparam xil_axi_ulong BASE = 32'hC0000000;
    localparam bit [31:0] CTRL   = 32'h0;
    localparam bit [31:0] KEY    = 32'h4;
    localparam bit [31:0] STATUS = 32'h8;
    localparam bit [31:0] VECTOR = 32'hC;

    bit aclk = 0;
    bit aresetn = 0;
    xil_axi_prot_t prot = 0;
    int passed = 0;

    // Tao xung nhip 100 MHz, chu ky 10 ns
    always #5ns aclk = ~aclk;

    // Khoi tao khoi can kiem thu
    design_1_wrapper DUT (
        .aclk_0(aclk),
        .aresetn_0(aresetn)
    );

    design_1_axi_vip_0_0_mst_t master_agent;

    // Ghi du lieu vao thanh ghi qua AXI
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

    // Doc du lieu tu thanh ghi qua AXI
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

    // So sanh gia tri doc duoc voi gia tri mong muon
    task automatic check_reg(input bit [31:0] offset,
                             input bit [31:0] expected);
        bit [31:0] actual;

        rd(offset, actual);

        if (actual !== expected)
            $fatal(1, "FAIL: offset=%h expected=%h actual=%h",
                   offset, expected, actual);
    endtask

    // Cho CAM xu ly xong
    // STATUS[1] la DONE, STATUS[0] la BUSY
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

    // Ghi khoa vao o nho co dia chi idx
    // CTRL[7:4] chua dia chi, CTRL[3:0] chua ma lenh
    task automatic write_entry(input bit [3:0] idx,
                               input bit [31:0] key);
        wr(KEY, key);
        wr(CTRL, {24'b0, idx, 4'b0001});

        wait_done();

        check_reg(STATUS, 32'h00000002);
    endtask

    // Xoa o nho tai dia chi idx
    task automatic delete_entry(input bit [3:0] idx);

        wr(CTRL, {24'b0, idx, 4'b0100});

        wait_done();

        check_reg(STATUS, 32'h00000002);
    endtask

    // Tim kiem khoa va kiem tra ket qua tra ve
    // STATUS[8:5]: dia chi khop
    // STATUS[4]: MULTI, STATUS[3]: MISS, STATUS[2]: HIT
    // VECTOR[31:16]: cac o nho hop le
    // VECTOR[15:0]: cac o nho khop khoa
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

        // Tao gia tri STATUS mong muon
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

    // Tang bo dem khi mot bai kiem thu thanh cong
    task automatic pass_case(input string name);
        passed++;
        $display("PASS: %s", name);
    endtask

    // Gioi han thoi gian mo phong de tranh bi treo
    initial begin
        #100000ns;
        $fatal(1,
            "GLOBAL TIMEOUT: AXI transaction or testbench stalled");
    end

    initial begin

        // Khoi tao AXI VIP o che do master
        master_agent = new(
            "master vip agent",
            DUT.design_1_i.axi_vip_0.inst.IF
        );

        master_agent.start_master();

        // Reset he thong truoc khi kiem thu
        #200ns;
        @(negedge aclk);
        aresetn = 1;
        #50ns;

        // TC01: Kiem tra reset va doc ghi thanh ghi KEY
        check_reg(CTRL,   32'h0);
        check_reg(KEY,    32'h0);
        check_reg(STATUS, 32'h0);
        check_reg(VECTOR, 32'h0);

        wr(KEY, 32'h12345678);
        check_reg(KEY, 32'h12345678);

        pass_case("TC01 RESET AND KEY READBACK");


        // TC02: Ghi khoa 100 vao o nho so 5
        write_entry(4'd5, 32'h00000064);

        check_reg(VECTOR, 32'h00200000);
        check_reg(CTRL, 32'h0);

        pass_case("TC02 WRITE");


        // TC03: Tim kiem khoa vua ghi tai dia chi 5
        search_entry(
            32'h00000064,
            4'd5,
            1'b1,
            1'b0,
            16'h0020,
            16'h0020
        );

        // Kiem tra DONE van duoc giu sau nhieu chu ky xung nhip
        repeat (10) @(posedge aclk);

        check_reg(STATUS, 32'h000000A6);

        pass_case("TC03 SINGLE HIT AND STICKY DONE");


        // TC04: Tim kiem khoa khong co trong CAM
        search_entry(
            32'h000000FF,
            4'd0,
            1'b0,
            1'b0,
            16'h0020,
            16'h0000
        );

        pass_case("TC04 MISS");


        // TC05: Ghi cung mot khoa vao hai o nho
        // Khi co nhieu ket qua, uu tien dia chi nho nhat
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


        // TC06: Xoa o nho so 2
        // Sau khi xoa, khoa chi con khop tai dia chi 5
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


        // TC07: Kiem tra khoa bang 0 tai dia chi 0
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


        // TC08: Kiem tra o nho co dia chi lon nhat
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


        // TC09: Ghi de khoa moi vao o nho so 5
        write_entry(4'd5, 32'hABCDEF01);

        // Khoa cu khong con khop
        search_entry(
            32'h00000064,
            4'd0,
            1'b0,
            1'b0,
            16'h8021,
            16'h0000
        );

        // Tim kiem khoa moi
        search_entry(
            32'hABCDEF01,
            4'd5,
            1'b1,
            1'b0,
            16'h8021,
            16'h0020
        );

        pass_case("TC09 OVERWRITE");


        // TC10: Kiem tra thanh ghi chi doc va lenh khong hop le
        // Cac thao tac nay khong lam thay doi du lieu
        wr(STATUS, 32'hFFFFFFFF);
        wr(VECTOR, 32'hFFFFFFFF);

        // Lenh sai do kich hoat WRITE va SEARCH cung luc
        wr(CTRL, 32'h00000053);

        check_reg(CTRL,   32'h0);
        check_reg(KEY,    32'hABCDEF01);
        check_reg(STATUS, 32'h000000A6);
        check_reg(VECTOR, 32'h80210020);

        pass_case("TC10 READ-ONLY AND INVALID COMMAND");


        // TC11: Ghi cung mot khoa vao toan bo 16 o nho
        for (int i = 0; i < 16; i++)
            write_entry(i[3:0], 32'hA5A5A5A5);

        // Kiem tra tat ca 16 o nho deu khop
        search_entry(
            32'hA5A5A5A5,
            4'd0,
            1'b1,
            1'b1,
            16'hFFFF,
            16'hFFFF
        );

        pass_case("TC11 ALL 16 ENTRIES MATCH");


        // TC12: Kiem tra reset bang phan mem
        // Reset xoa CAM va trang thai nhung giu nguyen KEY
        // Lenh reset khong bat co DONE
        wr(CTRL, 32'h00000008);

        repeat (4) @(posedge aclk);

        check_reg(STATUS, 32'h0);
        check_reg(VECTOR, 32'h0);
        check_reg(KEY, 32'hA5A5A5A5);

        // Sau reset, khong con o nho nao hop le
        search_entry(
            32'hA5A5A5A5,
            4'd0,
            1'b0,
            1'b0,
            16'h0000,
            16'h0000
        );

        pass_case("TC12 SOFTWARE RESET");


        // In ket qua tong hop va ket thuc mo phong
        $display("KET QUA: TAT CA DUNG - %0d/12 AXI TESTS PASSED",
                 passed);

        $finish;

    end

endmodule