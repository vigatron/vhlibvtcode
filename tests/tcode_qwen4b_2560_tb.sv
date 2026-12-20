`timescale 1ns/1ps

// ===========================================================================
// tcode_qwen4b_2560_tb — приём 5 реальных TCode группы «qwen3.5-4b-vec-2560».
// Источник векторов: docs/tcode_qwen4b_2560.md.
// Проверяется приём кадров, tlen=N, последовательность 2-битных кодов и
// потоковое чтение через rd/tavail/obus, паузы rx_en=0.
// DUT: src/tcode.v (Verilog-2005). TB: SystemVerilog-2012.
// ===========================================================================
module tcode_qwen4b_2560_tb;

    logic       clk;
    logic       rst;
    logic       rx_start;
    logic       rx_en;
    logic [7:0] rx_data;
    logic       rd;
    wire  [1:0] obus;
    wire        tavail;
    wire  [7:0] tlen;
    wire        busy;
    wire        error;

    tcode #(
        .TC_MAXBYTES (16),
        .TBUFF_BYTES (32)
    ) dut (
        .clk      (clk),
        .rst      (rst),
        .rx_start (rx_start),
        .rx_en    (rx_en),
        .rx_data  (rx_data),
        .rd       (rd),
        .obus     (obus),
        .tavail   (tavail),
        .tlen     (tlen),
        .busy     (busy),
        .error    (error)
    );

    // ------------------------------------------------------------------
    // Отладочные шины для gtkwave (Icarus не пишет памяти в VCD)
    // ------------------------------------------------------------------
    wire        dbg_slot_wr  = dut.slot_wr;
    wire        dbg_slot_rd  = dut.slot_rd;
    wire        dbg_wr_active = dut.wr_active;
    wire [4:0]  dbg_wr_ptr   = dut.wr_ptr;
    wire [6:0]  dbg_rd_ptr   = dut.rd_ptr;
    wire        dbg_act0     = dut.slot_active[0];
    wire        dbg_act1     = dut.slot_active[1];
    wire [7:0]  dbg_n0       = dut.slot_n[0];
    wire [7:0]  dbg_n1       = dut.slot_n[1];
    wire [4:0]  dbg_nb0      = dut.slot_nbytes[0];
    wire [4:0]  dbg_nb1      = dut.slot_nbytes[1];
    wire [7:0]  dbg_cur_byte = dut.tcodebuff[{dut.slot_rd, dut.rd_ptr[5:2]}];
    wire [7:0]  dbg_buf0     = dut.tcodebuff[0];
    wire [7:0]  dbg_buf1     = dut.tcodebuff[1];
    wire [7:0]  dbg_buf16    = dut.tcodebuff[16];
    wire [7:0]  dbg_buf17    = dut.tcodebuff[17];

    initial clk = 1'b0;
    always #3.76 clk = ~clk;   // 133 МГц

    initial begin
        #2000000;
        $display("[ERROR] Testbench timeout!");
        $finish;
    end

    integer errors;

    // ------------------------------------------------------------------
    // Векторы группы: tcode[0] в младшем байте.
    // ------------------------------------------------------------------
    localparam integer NVEC = 5;
    logic [127:0] tcode_mem [0:NVEC-1];
    integer       tcode_len_mem [0:NVEC-1];

    initial begin
        tcode_mem[0] = 128'h000000000000000000000000C934F20C; tcode_len_mem[0] = 5; // 0CF234C900 (N=13)
        tcode_mem[1] = 128'h0000000000000000000000005033F10B; tcode_len_mem[1] = 4; // 0BF13350 (N=12)
        tcode_mem[2] = 128'h00000000000000000000000090E3F00B; tcode_len_mem[2] = 4; // 0BF0E390 (N=12)
        tcode_mem[3] = 128'h000000000000000000000080318EF80D; tcode_len_mem[3] = 5; // 0DF88E3180 (N=14)
        tcode_mem[4] = 128'h000000000000000000000000D434F80C; tcode_len_mem[4] = 5; // 0CF834D400 (N=13)
    end

    // Ожидаемый 2-битный тип k (MSB-first, 4 типа на байт).
    function automatic [1:0] code_of(input [127:0] frame, input integer k);
        logic [7:0] b;
        begin
            b = frame[8*(1 + (k >> 2)) +: 8];
            code_of = (b >> ((3 - (k % 4)) * 2)) & 2'b11;
        end
    endfunction

    task automatic do_reset;
        begin
            rst      = 1'b1;
            rx_start = 1'b0;
            rx_en    = 1'b0;
            rx_data  = 8'h00;
            rd       = 1'b0;
            repeat (5) @(negedge clk);
            rst   = 1'b0;
            repeat (10) @(posedge clk); #1;
        end
    endtask

    // Один такт: выставить beat и дождаться его приёма DUT.
    task automatic send_beat(input logic start, input logic [7:0] data);
        begin
            @(posedge clk); #1;
            rx_start = start;
            rx_en    = 1'b1;
            rx_data  = data;
            @(posedge clk); #1;
            rx_start = 1'b0;
            rx_en    = 1'b0;
            rx_data  = 8'h00;
        end
    endtask

    // Отправить кадр; при pause_after>=0 вставить nops пауз rx_en=0.
    task automatic send_frame_pause(input [127:0] frame, input integer len,
                                    input integer pause_after, input integer nops);
        integer i;
        begin
            for (i = 0; i < len; i = i + 1) begin
                @(posedge clk); #1;
                if ((i == (pause_after + 1)) && (nops > 0)) begin
                    rx_start = 1'b0;
                    rx_en    = 1'b0;
                    rx_data  = 8'h00;
                    repeat (nops) @(posedge clk); #1;
                end
                rx_start = (i == 0) ? 1'b1 : 1'b0;
                rx_en    = 1'b1;
                rx_data  = frame[8*i +: 8];
            end
            @(posedge clk); #1;
            rx_start = 1'b0;
            rx_en    = 1'b0;
            rx_data  = 8'h00;
        end
    endtask

    // Запросить один код: rd=1 в T -> обновление obus в T+1.
    task automatic read_one(input [1:0] exp, input integer tag);
        begin
            if (tavail !== 1'b1) begin
                $display("  ERROR[%0d]: tavail=0 before rd", tag);
                errors = errors + 1;
            end
            rd = 1'b1;
            @(posedge clk); #1;
            rd = 1'b0;
            if (obus !== exp) begin
                $display("  ERROR[%0d]: obus=%b exp=%b", tag, obus, exp);
                errors = errors + 1;
            end
        end
    endtask

    // Потоковое чтение: байты принимаются по одному, доступные коды
    // вычитываются сразу, не дожидаясь полного кадра.
    task automatic stream_frame(input [127:0] frame, input integer len,
                                input integer n, input integer tag);
        integer d, k;
        begin
            send_beat(1'b1, frame[7:0]);
            if (error !== 1'b0) begin
                $display("  ERROR[%0d]: error=1 after header", tag);
                errors = errors + 1;
            end
            if (tlen !== n[7:0]) begin
                $display("  ERROR[%0d]: tlen=%0d exp=%0d after header", tag, tlen, n);
                errors = errors + 1;
            end
            if (busy !== 1'b1) begin
                $display("  ERROR[%0d]: busy=0 after header", tag);
                errors = errors + 1;
            end
            if (tavail !== 1'b0) begin
                $display("  ERROR[%0d]: tavail=1 before data bytes", tag);
                errors = errors + 1;
            end

            k = 0;
            for (d = 1; d < len; d = d + 1) begin
                send_beat(1'b0, frame[8*d +: 8]);
                while ((k < n) && (tavail === 1'b1)) begin
                    read_one(code_of(frame, k), tag*1000 + k);
                    k = k + 1;
                    if ((k < n) && (tlen !== n[7:0])) begin
                        $display("  ERROR[%0d]: tlen changed to %0d", tag, tlen);
                        errors = errors + 1;
                    end
                end
                if (k < n) begin
                    if (tavail !== 1'b0) begin
                        $display("  ERROR[%0d]: tavail=1 with unreceived byte", tag);
                        errors = errors + 1;
                    end
                    if (tlen !== n[7:0]) begin
                        $display("  ERROR[%0d]: tlen=%0d exp=%0d", tag, tlen, n);
                        errors = errors + 1;
                    end
                    if (busy !== 1'b1) begin
                        $display("  ERROR[%0d]: busy=0 with partial frame", tag);
                        errors = errors + 1;
                    end
                end
            end

            if (k != n) begin
                $display("  ERROR[%0d]: read %0d codes, expected %0d", tag, k, n);
                errors = errors + 1;
            end
            if (tavail !== 1'b0) begin
                $display("  ERROR[%0d]: tavail=1 after all codes", tag);
                errors = errors + 1;
            end
            if (tlen !== 8'd0) begin
                $display("  ERROR[%0d]: tlen=%0d after all codes", tag, tlen);
                errors = errors + 1;
            end
            if (busy !== 1'b0) begin
                $display("  ERROR[%0d]: busy=1 after all codes", tag);
                errors = errors + 1;
            end
            if (error !== 1'b0) begin
                $display("  ERROR[%0d]: error=1 for valid TCode", tag);
                errors = errors + 1;
            end
        end
    endtask

    // ------------------------------------------------------------------
    // Основной сценарий
    // ------------------------------------------------------------------
    integer v, k, n, len;
    logic [127:0] cur;

    initial begin
        errors = 0;
        do_reset();

        $display("\n=== tcode: qwen3.5-4b-vec-2560 (5 real TCode) ===");

        for (v = 0; v < NVEC; v = v + 1) begin
            cur = tcode_mem[v];
            len = tcode_len_mem[v];
            n   = cur[7:0] + 1;
            $display("--- vector %0d: N=%0d, %0d bytes ---", v + 1, n, len);

            if (len != (1 + ((n + 3) >> 2))) begin
                $display("  ERROR[%0d]: vector length %0d != expected %0d",
                         v + 1, len, 1 + ((n + 3) >> 2));
                errors = errors + 1;
            end

            if ((v % 2) == 0) begin
                // Потоковое чтение по мере приёма байт.
                stream_frame(cur, len, n, v + 1);
            end else begin
                // Приём целиком с паузой rx_en=0, затем чтение.
                if (len > 2)
                    send_frame_pause(cur, len, 1, 2);
                else
                    send_frame_pause(cur, len, -1, 0);

                if (error !== 1'b0) begin
                    $display("  ERROR[%0d]: error=1 for valid TCode", v + 1);
                    errors = errors + 1;
                end
                if (tlen !== n[7:0]) begin
                    $display("  ERROR[%0d]: tlen=%0d exp=%0d", v + 1, tlen, n);
                    errors = errors + 1;
                end
                if (busy !== 1'b1) begin
                    $display("  ERROR[%0d]: busy=0 with full frame", v + 1);
                    errors = errors + 1;
                end
                if (tavail !== 1'b1) begin
                    $display("  ERROR[%0d]: tavail=0 with full frame", v + 1);
                    errors = errors + 1;
                end

                for (k = 0; k < n; k = k + 1) begin
                    if (tlen !== n[7:0]) begin
                        $display("  ERROR[%0d]: tlen=%0d exp=%0d (code %0d)",
                                 v + 1, tlen, n, k);
                        errors = errors + 1;
                    end
                    read_one(code_of(cur, k), (v + 1)*1000 + k);
                end

                if (tavail !== 1'b0) begin
                    $display("  ERROR[%0d]: tavail=1 after all codes", v + 1);
                    errors = errors + 1;
                end
                if (tlen !== 8'd0) begin
                    $display("  ERROR[%0d]: tlen=%0d after all codes", v + 1, tlen);
                    errors = errors + 1;
                end
                if (busy !== 1'b0) begin
                    $display("  ERROR[%0d]: busy=1 after all codes", v + 1);
                    errors = errors + 1;
                end
            end

            repeat (2) @(posedge clk); #1;
        end

        $display("\n=== Summary ===");
        $display("Vectors: %0d, errors: %0d", NVEC, errors);
        if (errors == 0) begin
            $display("TEST PASSED");
            rx_start = 1'b0;
            rx_en    = 1'b0;
            rd       = 1'b0;
            repeat (10) @(posedge clk);
            $finish;
        end else begin
            $display("TEST FAILED");
            $fatal(1, "tcode_qwen4b_2560_tb: %0d errors", errors);
        end
    end

    initial begin
        $dumpfile("build/tcode_qwen4b_2560_tb.vcd");
        $dumpvars(0, tcode_qwen4b_2560_tb);
    end

endmodule
