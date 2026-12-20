`timescale 1ns/1ps

// ===========================================================================
// dport_ram_2k_tb — проверка DPORT_RAM_2K (dual-port RAM 512 x 32).
//
// Проверяется:
//   * запись/чтение через оба порта и их независимость;
//   * латентность чтения 1 такт и обновление rdata каждый такт;
//   * we=0 не изменяет память;
//   * read-old при одновременной записи/чтении на одном порту (A и B);
//   * граничные адреса 0, 255, 256, 511;
//   * полный проход по всем 512 адресам;
//   * отсутствие X на выходах.
// Коллизия A/B по одному адресу не проверяется (не определена требованиями).
// DUT: src/dport_ram_2k.v. TB: SystemVerilog-2012.
// ===========================================================================
module dport_ram_2k_tb;

    logic        clk;
    logic        we_a;
    logic [8:0]  addr_a;
    logic [31:0] wdata_a;
    wire  [31:0] rdata_a;
    logic        we_b;
    logic [8:0]  addr_b;
    logic [31:0] wdata_b;
    wire  [31:0] rdata_b;

    DPORT_RAM_2K dut (
        .clk     (clk),
        .we_a    (we_a),
        .addr_a  (addr_a),
        .wdata_a (wdata_a),
        .rdata_a (rdata_a),
        .we_b    (we_b),
        .addr_b  (addr_b),
        .wdata_b (wdata_b),
        .rdata_b (rdata_b)
    );

    function automatic [31:0] pat(input [8:0] a);
        pat = { ~a[7:0], a[7:0], a[7:0], a[7:0] };
    endfunction

    task automatic check_a(input [31:0] exp, input string name);
        if (rdata_a !== exp) begin
            $display("[ERROR] %s: rdata_a=0x%08x, expected 0x%08x",
                     name, rdata_a, exp);
            $fatal(1, "TEST FAILED");
        end
    endtask

    task automatic check_b(input [31:0] exp, input string name);
        if (rdata_b !== exp) begin
            $display("[ERROR] %s: rdata_b=0x%08x, expected 0x%08x",
                     name, rdata_b, exp);
            $fatal(1, "TEST FAILED");
        end
    endtask

    integer i;

    initial begin
        clk     = 1'b0;
        we_a    = 1'b0;
        addr_a  = 9'd0;
        wdata_a = 32'd0;
        we_b    = 1'b0;
        addr_b  = 9'd0;
        wdata_b = 32'd0;
    end

    always #5 clk = ~clk;

    initial begin
        $dumpfile("build/dport_ram_2k_tb.vcd");
        $dumpvars(0, dport_ram_2k_tb);
    end

    // Watchdog
    initial begin
        #5000000;
        $display("[ERROR] Testbench timeout!");
        $fatal(1, "TEST FAILED");
    end

    initial begin
        // Пауза после снятия сброса (у DUT сброса нет)
        repeat (10) @(posedge clk);
        #1;

        // T1: запись через A -> чтение через B
        we_a = 1'b1; addr_a = 9'h010; wdata_a = 32'hDEADBEEF;
        @(posedge clk); #1;
        we_a = 1'b0; addr_b = 9'h010;
        @(posedge clk); #1;
        check_b(32'hDEADBEEF, "T1 write A -> read B");

        // T2: запись через B -> чтение через A
        we_b = 1'b1; addr_b = 9'h020; wdata_b = 32'h11223344;
        @(posedge clk); #1;
        we_b = 1'b0; addr_a = 9'h020;
        @(posedge clk); #1;
        check_a(32'h11223344, "T2 write B -> read A");

        // T3: одновременная запись A и чтение B по разным адресам
        we_a = 1'b1; addr_a = 9'h030; wdata_a = 32'hCAFEBABE;
        addr_b = 9'h020; we_b = 1'b0;
        @(posedge clk); #1;
        check_b(32'h11223344, "T3 write A + read B");
        we_a = 1'b0; addr_b = 9'h030;
        @(posedge clk); #1;
        check_b(32'hCAFEBABE, "T3b read newly written word");

        // T4: одновременное чтение A и B по разным адресам;
        //     плюс проверка обновления rdata в следующем такте
        addr_a = 9'h010; addr_b = 9'h030;
        @(posedge clk); #1;
        check_a(32'hDEADBEEF, "T4 read A port");
        check_b(32'hCAFEBABE, "T4 read B port");
        addr_a = 9'h030; addr_b = 9'h010;
        @(posedge clk); #1;
        check_a(32'hCAFEBABE, "T4b read A next cycle");
        check_b(32'hDEADBEEF, "T4b read B next cycle");

        // T5: we=0 не изменяет память
        we_a = 1'b0; addr_a = 9'h030; wdata_a = 32'h00000000;
        @(posedge clk); #1;
        addr_b = 9'h030;
        @(posedge clk); #1;
        check_b(32'hCAFEBABE, "T5 we=0 no write");

        // T6: read-old на порту A
        we_a = 1'b1; addr_a = 9'h040; wdata_a = 32'h11111111;
        @(posedge clk); #1;
        we_a = 1'b1; addr_a = 9'h040; wdata_a = 32'h22222222;
        @(posedge clk); #1;
        check_a(32'h11111111, "T6 read-old port A");
        we_a = 1'b0;
        @(posedge clk); #1;
        check_a(32'h22222222, "T6b new value port A");

        // T7: read-old на порту B
        we_b = 1'b1; addr_b = 9'h050; wdata_b = 32'h33333333;
        @(posedge clk); #1;
        we_b = 1'b1; addr_b = 9'h050; wdata_b = 32'h44444444;
        @(posedge clk); #1;
        check_b(32'h33333333, "T7 read-old port B");
        we_b = 1'b0;
        @(posedge clk); #1;
        check_b(32'h44444444, "T7b new value port B");

        // T8: граничные адреса и отсутствие затирания соседей
        we_a = 1'b1; addr_a = 9'd0;   wdata_a = pat(9'd0);
        @(posedge clk); #1;
        we_a = 1'b1; addr_a = 9'd255; wdata_a = pat(9'd255);
        @(posedge clk); #1;
        we_a = 1'b1; addr_a = 9'd256; wdata_a = pat(9'd256);
        @(posedge clk); #1;
        we_a = 1'b1; addr_a = 9'd511; wdata_a = pat(9'd511);
        @(posedge clk); #1;
        we_a = 1'b0; addr_b = 9'd0;   we_b = 1'b0;
        @(posedge clk); #1; check_b(pat(9'd0),   "T8 boundary addr 0");
        addr_b = 9'd255;
        @(posedge clk); #1; check_b(pat(9'd255), "T8 boundary addr 255");
        addr_b = 9'd256;
        @(posedge clk); #1; check_b(pat(9'd256), "T8 boundary addr 256");
        addr_b = 9'd511;
        @(posedge clk); #1; check_b(pat(9'd511), "T8 boundary addr 511");
        addr_b = 9'h040;
        @(posedge clk); #1; check_b(32'h22222222, "T8 neighbour intact");

        // T9: полный проход по всем 512 адресам (streaming)
        for (i = 0; i < 512; i = i + 1) begin
            we_a    = 1'b1;
            addr_a  = i[8:0];
            wdata_a = pat(i[8:0]);
            @(posedge clk); #1;
        end
        we_a = 1'b0;

        we_b = 1'b0; addr_b = 9'd0;
        @(posedge clk); #1;
        for (i = 0; i < 512; i = i + 1) begin
            if (rdata_b !== pat(i[8:0])) begin
                $display("[ERROR] T9 full read: addr=%0d rdata_b=0x%08x expected 0x%08x",
                         i, rdata_b, pat(i[8:0]));
                $fatal(1, "TEST FAILED");
            end
            if (i < 511) begin
                addr_b = (i + 1);
            end
            @(posedge clk); #1;
        end

        // Финальные пустые такты
        we_a = 1'b0; we_b = 1'b0;
        repeat (10) @(posedge clk);
        #1;

        $display("[INFO] TEST PASSED");
        $finish;
    end

endmodule
