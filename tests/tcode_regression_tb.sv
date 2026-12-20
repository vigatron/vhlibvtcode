`timescale 1ns/1ps

// ===========================================================================
// tcode_regression_tb — регрессия потокового приёмника/читателя tcode:
//   * граничные N=1, 2, 60, все типы F/L/R/B;
//   * паузы rx_en=0 (заголовок/данные);
//   * потоковое чтение до полного кадра, доступность байта с T+1;
//   * латентность rd 1 такт, rd при tavail=0, удержание obus;
//   * ping-pong, back-to-back, одновременный приём и чтение;
//   * ошибки E1–E5, приоритеты, сброс error (валидный старт и rst);
//   * структурно-повреждённые TCode как валидные кадры для транспорта.
//
// DUT: src/tcode.v (Verilog-2005). TB: SystemVerilog-2012.
// ===========================================================================
module tcode_regression_tb;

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
    wire        dbg_slot_wr   = dut.slot_wr;
    wire        dbg_slot_rd   = dut.slot_rd;
    wire        dbg_wr_active = dut.wr_active;
    wire [4:0]  dbg_wr_ptr    = dut.wr_ptr;
    wire [6:0]  dbg_rd_ptr    = dut.rd_ptr;
    wire        dbg_act0      = dut.slot_active[0];
    wire        dbg_act1      = dut.slot_active[1];
    wire [7:0]  dbg_n0        = dut.slot_n[0];
    wire [7:0]  dbg_n1        = dut.slot_n[1];
    wire [4:0]  dbg_nb0       = dut.slot_nbytes[0];
    wire [4:0]  dbg_nb1       = dut.slot_nbytes[1];
    wire [7:0]  dbg_cur_byte  = dut.tcodebuff[{dut.slot_rd, dut.rd_ptr[5:2]}];
    wire [7:0]  dbg_buf0      = dut.tcodebuff[0];
    wire [7:0]  dbg_buf1      = dut.tcodebuff[1];
    wire [7:0]  dbg_buf16     = dut.tcodebuff[16];
    wire [7:0]  dbg_buf17     = dut.tcodebuff[17];

    initial clk = 1'b0;
    always #3.76 clk = ~clk;   // 133 МГц

    initial begin
        #5000000;
        $display("[ERROR] Testbench timeout!");
        $finish;
    end

    integer errors;

    // ------------------------------------------------------------------
    // Синтетические кадры для регрессии транспорта
    // ------------------------------------------------------------------
    // 06 1B C0: N=7, FLRBBFF, 3 байта
    localparam [127:0] FRAME_SYN7 = 128'h00C01B06;
    // 08 1B D8 00: N=9, FLRBBLRFF, 4 байта
    localparam [127:0] FRAME_SYN9 = 128'h00D81B08;
    // 04 1B 00: N=5, FLRBF (все типы кодов F,L,R,B)
    localparam [127:0] FRAME_ALLTYPES = 128'h00001B04;

    // ------------------------------------------------------------------
    // Формирование кадров
    // ------------------------------------------------------------------
    // N типов, все t (включая последний).
    function automatic [127:0] pack_all(input integer n, input [1:0] t);
        logic [127:0] f;
        integer k, bi, sh;
        begin
            f = 128'h0;
            f[7:0] = n - 1;
            for (k = 0; k < n; k = k + 1) begin
                bi = 1 + (k >> 2);
                sh = (3 - (k % 4)) * 2;
                f[8*bi +: 8] = f[8*bi +: 8] | (t << sh);
            end
            pack_all = f;
        end
    endfunction

    // N типов: n-1 раз body, последний — F.
    function automatic [127:0] pack_types(input integer n, input [1:0] body);
        logic [127:0] f;
        logic [1:0]   t;
        integer k, bi, sh;
        begin
            f = 128'h0;
            f[7:0] = n - 1;
            for (k = 0; k < n; k = k + 1) begin
                t  = (k == (n - 1)) ? 2'b00 : body;
                bi = 1 + (k >> 2);
                sh = (3 - (k % 4)) * 2;
                f[8*bi +: 8] = f[8*bi +: 8] | (t << sh);
            end
            pack_types = f;
        end
    endfunction

    // Ожидаемый 2-битный тип k (MSB-first, 4 типа на байт).
    function automatic [1:0] code_of(input [127:0] frame, input integer k);
        logic [7:0] b;
        begin
            b = frame[8*(1 + (k >> 2)) +: 8];
            code_of = (b >> ((3 - (k % 4)) * 2)) & 2'b11;
        end
    endfunction

    // ------------------------------------------------------------------
    // Стимулы и проверки
    // ------------------------------------------------------------------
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

    // Полный приём кадра, затем чтение всех N кодов.
    task automatic run_full(input [127:0] frame, input integer len,
                            input integer n, input integer tag);
        integer k;
        logic [1:0] last;
        begin
            send_frame_pause(frame, len, -1, 0);
            if (error !== 1'b0) begin
                $display("  ERROR[%0d]: error=1 for valid frame", tag);
                errors = errors + 1;
            end
            if (tlen !== n[7:0]) begin
                $display("  ERROR[%0d]: tlen=%0d exp=%0d", tag, tlen, n);
                errors = errors + 1;
            end
            if (busy !== 1'b1) begin
                $display("  ERROR[%0d]: busy=0 with full frame", tag);
                errors = errors + 1;
            end
            if (tavail !== 1'b1) begin
                $display("  ERROR[%0d]: tavail=0 with full frame", tag);
                errors = errors + 1;
            end
            for (k = 0; k < n; k = k + 1) begin
                if (tlen !== n[7:0]) begin
                    $display("  ERROR[%0d]: tlen=%0d exp=%0d (code %0d)",
                             tag, tlen, n, k);
                    errors = errors + 1;
                end
                read_one(code_of(frame, k), tag*100 + k);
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
                $display("  ERROR[%0d]: error=1 after valid read", tag);
                errors = errors + 1;
            end
            last = code_of(frame, n - 1);
            @(posedge clk); #1;
            if (obus !== last) begin
                $display("  ERROR[%0d]: obus not held (%b exp %b)",
                         tag, obus, last);
                errors = errors + 1;
            end
            @(posedge clk); #1;
            if (obus !== last) begin
                $display("  ERROR[%0d]: obus not held (%b exp %b)",
                         tag, obus, last);
                errors = errors + 1;
            end
        end
    endtask

    // ------------------------------------------------------------------
    // Основной сценарий
    // ------------------------------------------------------------------
    integer k;
    logic [127:0] f1, f2, f5, f8, f60l, f60r, f28b, fnew;
    logic [1:0]   old_obus, last_code;
    logic [7:0]   old_tlen;
    integer       nlast;

    initial begin
        errors = 0;
        do_reset();

        $display("\n=== tcode regression ===");

        // ------------------------------------------------------------------
        // A. Граничные размеры и все типы кодов
        // ------------------------------------------------------------------
        $display("--- A1: N=1 (single F) ---");
        f1 = pack_all(1, 2'b00);
        run_full(f1, 2, 1, 11);

        $display("--- A2: N=2 (L,F) ---");
        f2 = pack_types(2, 2'b01);
        run_full(f2, 2, 2, 12);

        $display("--- A3: N=5 all types F,L,R,B,F ---");
        run_full(FRAME_ALLTYPES, 3, 5, 13);

        $display("--- A4: N=60 left spine (59*L + F) ---");
        f60l = pack_types(60, 2'b01);
        run_full(f60l, 16, 60, 14);

        $display("--- A5: N=60 right spine (59*R + F) ---");
        f60r = pack_types(60, 2'b10);
        run_full(f60r, 16, 60, 15);

        // ------------------------------------------------------------------
        // B. Паузы rx_en=0
        // ------------------------------------------------------------------
        $display("--- B: rx_en=0 pauses ---");
        // Пауза на idle не ставит error.
        repeat (3) @(posedge clk); #1;
        if (error !== 1'b0 || busy !== 1'b0) begin
            $display("  ERROR[B0]: idle NOP changed status"); errors = errors + 1;
        end

        send_beat(1'b1, FRAME_SYN7[7:0]);       // заголовок N=7
        if (tlen !== 8'd7 || busy !== 1'b1 || tavail !== 1'b0 ||
            error !== 1'b0) begin
            $display("  ERROR[B1]: after header tlen=%0d busy=%b tavail=%b error=%b",
                     tlen, busy, tavail, error);
            errors = errors + 1;
        end
        // Пауза после заголовка: счётчики и tlen сохраняются.
        repeat (3) @(posedge clk); #1;
        if (tlen !== 8'd7 || busy !== 1'b1 || tavail !== 1'b0 ||
            error !== 1'b0) begin
            $display("  ERROR[B2]: pause after header broke state");
            errors = errors + 1;
        end

        send_beat(1'b0, FRAME_SYN7[15:8]);      // байт данных 0
        if (tlen !== 8'd7 || busy !== 1'b1 || tavail !== 1'b1 ||
            error !== 1'b0) begin
            $display("  ERROR[B3]: after data byte 0 tavail=%b", tavail);
            errors = errors + 1;
        end
        // Пауза в середине кадра: кадр не завершается и не сбрасывается.
        repeat (2) @(posedge clk); #1;
        if (tlen !== 8'd7 || busy !== 1'b1 || tavail !== 1'b1 ||
            error !== 1'b0) begin
            $display("  ERROR[B4]: pause mid-frame broke state");
            errors = errors + 1;
        end

        send_beat(1'b0, FRAME_SYN7[23:16]);     // последний байт данных
        if (error !== 1'b0 || tlen !== 8'd7 || busy !== 1'b1 ||
            tavail !== 1'b1) begin
            $display("  ERROR[B5]: frame after pauses bad status");
            errors = errors + 1;
        end
        for (k = 0; k < 7; k = k + 1) begin
            if (tlen !== 8'd7) begin
                $display("  ERROR[B6]: tlen=%0d exp=7", tlen);
                errors = errors + 1;
            end
            read_one(code_of(FRAME_SYN7, k), 600 + k);
        end
        if (tlen !== 8'd0 || busy !== 1'b0 || tavail !== 1'b0) begin
            $display("  ERROR[B7]: not free after read");
            errors = errors + 1;
        end

        // ------------------------------------------------------------------
        // C. Потоковое чтение до приёма полного кадра
        // ------------------------------------------------------------------
        $display("--- C: streaming read before full frame ---");
        // FRAME_SYN9: N=9, байты 08 1B D8 00 (D=3)
        send_beat(1'b1, FRAME_SYN9[7:0]);
        if (tlen !== 8'd9 || busy !== 1'b1 || tavail !== 1'b0 ||
            error !== 1'b0) begin
            $display("  ERROR[C1]: after header wrong state");
            errors = errors + 1;
        end

        send_beat(1'b0, FRAME_SYN9[15:8]);    // байт 0 -> коды 0..3
        if (tavail !== 1'b1) begin
            $display("  ERROR[C2]: tavail=0 after first byte");
            errors = errors + 1;
        end
        for (k = 0; k < 4; k = k + 1) begin
            if (tlen !== 8'd9) begin
                $display("  ERROR[C3]: tlen changed to %0d", tlen);
                errors = errors + 1;
            end
            read_one(code_of(FRAME_SYN9, k), 700 + k);
        end
        if (tavail !== 1'b0 || tlen !== 8'd9 || busy !== 1'b1) begin
            $display("  ERROR[C4]: tavail=%b tlen=%0d busy=%b waiting byte 1",
                     tavail, tlen, busy);
            errors = errors + 1;
        end

        // rd=1 при tavail=0 игнорируется, obus удерживается.
        old_obus = obus;
        rd = 1'b1;
        @(posedge clk); #1;
        rd = 1'b0;
        if (obus !== old_obus) begin
            $display("  ERROR[C5]: obus changed on ignored rd"); errors = errors + 1;
        end
        if (tavail !== 1'b0 || busy !== 1'b1 || tlen !== 8'd9) begin
            $display("  ERROR[C6]: ignored rd changed state"); errors = errors + 1;
        end

        // Байт принят в такте T -> доступен с T+1.
        @(posedge clk); #1;
        rx_start = 1'b0;
        rx_en    = 1'b1;
        rx_data  = FRAME_SYN9[23:16];
        if (tavail !== 1'b0) begin
            $display("  ERROR[C7]: byte visible before capture edge");
            errors = errors + 1;
        end
        @(posedge clk); #1;
        rx_en   = 1'b0;
        rx_data = 8'h00;
        if (tavail !== 1'b1) begin
            $display("  ERROR[C8]: byte not visible at T+1");
            errors = errors + 1;
        end
        // Следующий код — индекс 4 (игнорированный rd не сдвинул rd_ptr).
        for (k = 4; k < 8; k = k + 1) begin
            read_one(code_of(FRAME_SYN9, k), 700 + k);
        end
        if (tavail !== 1'b0 || tlen !== 8'd9 || busy !== 1'b1) begin
            $display("  ERROR[C9]: waiting last byte wrong state");
            errors = errors + 1;
        end
        send_beat(1'b0, FRAME_SYN9[31:24]);   // последний байт -> код 8
        read_one(code_of(FRAME_SYN9, 8), 708);
        if (tavail !== 1'b0 || tlen !== 8'd0 || busy !== 1'b0 ||
            error !== 1'b0) begin
            $display("  ERROR[C10]: not free after streaming frame");
            errors = errors + 1;
        end

        // Одновременный приём и чтение одного слота.
        $display("--- C2: simultaneous rx and rd same slot ---");
        f8 = pack_types(8, 2'b01);                // N=8, L*7+F, D=2
        send_beat(1'b1, f8[7:0]);
        send_beat(1'b0, f8[15:8]);                // байт 0 принят
        // В одном такте: приём байта 1 и чтение кода 0.
        @(posedge clk); #1;
        rx_start = 1'b0;
        rx_en    = 1'b1;
        rx_data  = f8[23:16];
        rd       = 1'b1;
        @(posedge clk); #1;
        rx_en   = 1'b0;
        rx_data = 8'h00;
        rd      = 1'b0;
        if (obus !== code_of(f8, 0)) begin
            $display("  ERROR[C2a]: obus=%b exp=%b", obus, code_of(f8, 0));
            errors = errors + 1;
        end
        if (tlen !== 8'd8) begin
            $display("  ERROR[C2b]: tlen=%0d exp=8", tlen);
            errors = errors + 1;
        end
        for (k = 1; k < 8; k = k + 1) begin
            if (tlen !== 8'd8) begin
                $display("  ERROR[C2c]: tlen=%0d exp=8", tlen);
                errors = errors + 1;
            end
            read_one(code_of(f8, k), 800 + k);
        end
        if (tlen !== 8'd0 || busy !== 1'b0 || tavail !== 1'b0 ||
            error !== 1'b0) begin
            $display("  ERROR[C2d]: not free after simultaneous frame");
            errors = errors + 1;
        end

        // ------------------------------------------------------------------
        // D. Латентность 1 такт и удержание obus
        // ------------------------------------------------------------------
        $display("--- D: read latency and obus hold ---");
        send_frame_pause(FRAME_ALLTYPES, 3, -1, 0);
        if (tavail !== 1'b1 || tlen !== 8'd5) begin
            $display("  ERROR[D1]: frame not ready"); errors = errors + 1;
        end
        old_obus = obus;
        @(posedge clk); #1;
        rd = 1'b1;
        @(posedge clk); #1;
        rd = 1'b0;
        if (obus !== code_of(FRAME_ALLTYPES, 0)) begin
            $display("  ERROR[D2]: latched obus=%b exp=%b at T+1",
                     obus, code_of(FRAME_ALLTYPES, 0));
            errors = errors + 1;
        end
        // Без rd obus удерживает последнее значение.
        repeat (2) @(posedge clk); #1;
        if (obus !== code_of(FRAME_ALLTYPES, 0)) begin
            $display("  ERROR[D3]: obus not held"); errors = errors + 1;
        end
        if (tavail !== 1'b1 || tlen !== 8'd5 || busy !== 1'b1) begin
            $display("  ERROR[D4]: state changed without rd"); errors = errors + 1;
        end
        for (k = 1; k < 5; k = k + 1) begin
            if (tlen !== 8'd5) begin
                $display("  ERROR[D5]: tlen=%0d exp=5", tlen);
                errors = errors + 1;
            end
            read_one(code_of(FRAME_ALLTYPES, k), 900 + k);
        end
        if (tlen !== 8'd0 || busy !== 1'b0 || tavail !== 1'b0) begin
            $display("  ERROR[D6]: not free after read"); errors = errors + 1;
        end

        //rd при tavail=0 после кадра: obus удерживается, состояние не меняется.
        last_code = code_of(FRAME_ALLTYPES, 4);
        old_obus  = obus;
        rd = 1'b1;
        @(posedge clk); #1;
        rd = 1'b0;
        if (obus !== old_obus || obus !== last_code ||
            tlen !== 8'd0 || busy !== 1'b0 || tavail !== 1'b0) begin
            $display("  ERROR[D7]: rd at tavail=0 not ignored");
            errors = errors + 1;
        end

        // Непрерывное чтение: rd=1 несколько тактов подряд.
        $display("--- D2: continuous rd=1 ---");
        send_frame_pause(FRAME_SYN7, 3, -1, 0); // N=7
        @(posedge clk); #1;
        rd = 1'b1;
        for (k = 0; k < 7; k = k + 1) begin
            @(posedge clk); #1;
            if (obus !== code_of(FRAME_SYN7, k)) begin
                $display("  ERROR[D2_%0d]: obus=%b exp=%b", k, obus,
                         code_of(FRAME_SYN7, k));
                errors = errors + 1;
            end
            if ((k < 6) && (tlen !== 8'd7)) begin
                $display("  ERROR[D2_%0d]: tlen=%0d exp=7", k, tlen);
                errors = errors + 1;
            end
        end
        rd = 1'b0;
        if (tlen !== 8'd0 || busy !== 1'b0 || tavail !== 1'b0) begin
            $display("  ERROR[D2_end]: not free after continuous read");
            errors = errors + 1;
        end

        // ------------------------------------------------------------------
        // E. Ping-pong, back-to-back, независимые слоты
        // ------------------------------------------------------------------
        $display("--- E: ping-pong and back-to-back ---");
        do_reset();
        send_frame_pause(FRAME_SYN7, 3, -1, 0);     // A: N=7 -> слот 0
        send_frame_pause(FRAME_SYN9, 4, -1, 0);   // B: N=9 -> слот 1
        if (error !== 1'b0 || tlen !== 8'd7 || busy !== 1'b1 ||
            tavail !== 1'b1) begin
            $display("  ERROR[E1]: two queued frames bad status  tlen=%0d busy=%b tavail=%b error=%b",
                     tlen, busy, tavail, error);
            errors = errors + 1;
        end
        for (k = 0; k < 7; k = k + 1) begin
            if (tlen !== 8'd7) begin
                $display("  ERROR[E2]: tlen=%0d exp=7", tlen);
                errors = errors + 1;
            end
            read_one(code_of(FRAME_SYN7, k), 1100 + k);
        end
        // Слот A прочитан -> slot_rd=1, виден кадр B (tlen=9).
        if (error !== 1'b0 || tlen !== 8'd9 || busy !== 1'b1 ||
            tavail !== 1'b1) begin
            $display("  ERROR[E3]: second frame not switched in  tlen=%0d busy=%b tavail=%b error=%b",
                     tlen, busy, tavail, error);
            errors = errors + 1;
        end
        for (k = 0; k < 9; k = k + 1) begin
            if (tlen !== 8'd9) begin
                $display("  ERROR[E4]: tlen=%0d exp=9", tlen);
                errors = errors + 1;
            end
            read_one(code_of(FRAME_SYN9, k), 1200 + k);
        end
        if (error !== 1'b0 || tlen !== 8'd0 || busy !== 1'b0 ||
            tavail !== 1'b0) begin
            $display("  ERROR[E5]: not empty after two frames");
            errors = errors + 1;
        end

        // Одновременный приём в слот 1 и чтение слота 0.
        $display("--- E2: simultaneous rx slot1 / rd slot0 ---");
        send_frame_pause(FRAME_SYN7, 3, -1, 0);     // A полностью в слоте 0
        send_beat(1'b1, FRAME_SYN9[7:0]);          // B: заголовок в слот 1
        if (error !== 1'b0 || tlen !== 8'd7 || busy !== 1'b1) begin
            $display("  ERROR[E6]: B header disturbed A");
            errors = errors + 1;
        end
        for (k = 0; k < 3; k = k + 1)
            read_one(code_of(FRAME_SYN7, k), 1300 + k);
        send_beat(1'b0, FRAME_SYN9[15:8]);         // B: байт данных 0
        for (k = 3; k < 7; k = k + 1)
            read_one(code_of(FRAME_SYN7, k), 1300 + k);
        // A прочитан -> читается B (tlen=9), первый байт B уже принят.
        if (error !== 1'b0 || tlen !== 8'd9 || busy !== 1'b1 ||
            tavail !== 1'b1) begin
            $display("  ERROR[E7]: B not available after A  tlen=%0d busy=%b tavail=%b", tlen, busy, tavail);
            errors = errors + 1;
        end
        for (k = 0; k < 4; k = k + 1)
            read_one(code_of(FRAME_SYN9, k), 1400 + k);
        if (tavail !== 1'b0 || tlen !== 8'd9 || busy !== 1'b1) begin
            $display("  ERROR[E8]: B partial wrong state");
            errors = errors + 1;
        end
        // Дочитываем B по мере отправки оставшихся байт.
        send_beat(1'b0, FRAME_SYN9[23:16]); // B: байт данных 1
        if (tavail !== 1'b1 || tlen !== 8'd9) begin
            $display("  ERROR[E9]: B byte 1 not available");
            errors = errors + 1;
        end
        for (k = 4; k < 8; k = k + 1) begin
            if (tlen !== 8'd9) begin
                $display("  ERROR[E10]: tlen=%0d exp=9", tlen);
                errors = errors + 1;
            end
            read_one(code_of(FRAME_SYN9, k), 1400 + k);
        end
        if (tavail !== 1'b0 || tlen !== 8'd9 || busy !== 1'b1) begin
            $display("  ERROR[E11]: B waiting last byte wrong state");
            errors = errors + 1;
        end
        send_beat(1'b0, FRAME_SYN9[31:24]); // B: последний байт
        if (tavail !== 1'b1 || tlen !== 8'd9) begin
            $display("  ERROR[E12]: B last byte not available");
            errors = errors + 1;
        end
        read_one(code_of(FRAME_SYN9, 8), 1408);
        if (error !== 1'b0 || tlen !== 8'd0 || busy !== 1'b0 ||
            tavail !== 1'b0) begin
            $display("  ERROR[E13]: not empty after interleaved frames");
            errors = errors + 1;
        end

        // ------------------------------------------------------------------
        // F. Ошибки E1–E5 и сброс error
        // ------------------------------------------------------------------
        $display("--- F1: E1 (N>60) ---");
        do_reset();
        send_beat(1'b1, 8'h06);                   // N=7
        send_beat(1'b0, 8'h7E);                   // частичный кадр
        if (error !== 1'b0 || tlen !== 8'd7 || busy !== 1'b1) begin
            $display("  ERROR[F1a]: partial frame bad state");
            errors = errors + 1;
        end
        send_beat(1'b1, 8'h3C);                   // rx_data=60 -> N=61 > 60
        if (error !== 1'b1 || busy !== 1'b0 || tlen !== 8'd0 ||
            tavail !== 1'b0) begin
            $display("  ERROR[F1b]: E1 error=%b busy=%b tlen=%0d tavail=%b",
                     error, busy, tlen, tavail);
            errors = errors + 1;
        end
        // Последующий байт данных без заголовка -> E2.
        send_beat(1'b0, 8'h00);
        if (error !== 1'b1 || busy !== 1'b0 || tlen !== 8'd0 ||
            tavail !== 1'b0) begin
            $display("  ERROR[F1c]: byte after E1 not E2/ignored");
            errors = errors + 1;
        end
        // E1 из idle: rx_data=255.
        send_beat(1'b1, 8'hFF);
        if (error !== 1'b1 || busy !== 1'b0 || tlen !== 8'd0) begin
            $display("  ERROR[F1d]: E1 idle not rejected");
            errors = errors + 1;
        end
        // Валидный старт сбрасывает error.
        send_frame_pause(FRAME_SYN7, 3, -1, 0);
        if (error !== 1'b0 || tlen !== 8'd7 || busy !== 1'b1 ||
            tavail !== 1'b1) begin
            $display("  ERROR[F1e]: valid start after E1 failed error=%b", error);
            errors = errors + 1;
        end
        for (k = 0; k < 7; k = k + 1)
            read_one(code_of(FRAME_SYN7, k), 1500 + k);
        if (tlen !== 8'd0 || busy !== 1'b0 || tavail !== 1'b0 ||
            error !== 1'b0) begin
            $display("  ERROR[F1f]: not free after E1 recovery");
            errors = errors + 1;
        end

        // E1 при двух занятых слотах: кадры остаются читаемыми.
        do_reset();
        send_frame_pause(FRAME_SYN7, 3, -1, 0);
        send_frame_pause(FRAME_SYN9, 4, -1, 0);
        send_beat(1'b1, 8'h3C);                   // E1
        if (error !== 1'b1 || tlen !== 8'd7 || busy !== 1'b1 ||
            tavail !== 1'b1) begin
            $display("  ERROR[F1g]: E1 on full slots bad state");
            errors = errors + 1;
        end
        for (k = 0; k < 7; k = k + 1)
            read_one(code_of(FRAME_SYN7, k), 1600 + k);
        if (tlen !== 8'd9) begin
            $display("  ERROR[F1h]: tlen=%0d exp=9", tlen); errors = errors + 1;
        end
        for (k = 0; k < 9; k = k + 1)
            read_one(code_of(FRAME_SYN9, k), 1600 + k);
        if (tlen !== 8'd0 || busy !== 1'b0 || tavail !== 1'b0) begin
            $display("  ERROR[F1i]: frames lost after E1");
            errors = errors + 1;
        end

        $display("--- F2: E2 (orphan / extra byte) ---");
        do_reset();
        send_beat(1'b0, 8'hAA);                   // сиротский байт
        if (error !== 1'b1 || busy !== 1'b0 || tlen !== 8'd0 ||
            tavail !== 1'b0) begin
            $display("  ERROR[F2a]: E2 orphan error=%b busy=%b", error, busy);
            errors = errors + 1;
        end
        // Валидный заголовок N=1 очищает error.
        send_beat(1'b1, 8'h00);
        if (error !== 1'b0 || tlen !== 8'd1 || busy !== 1'b1 ||
            tavail !== 1'b0) begin
            $display("  ERROR[F2b]: valid header after E2 bad state");
            errors = errors + 1;
        end
        send_beat(1'b0, 8'h00);                   // D=1 -> кадр готов
        if (error !== 1'b0 || tlen !== 8'd1 || busy !== 1'b1 ||
            tavail !== 1'b1) begin
            $display("  ERROR[F2c]: frame after E2 not ready");
            errors = errors + 1;
        end
        // Лишний байт после D -> E2, готовый кадр остаётся валидным.
        send_beat(1'b0, 8'hFF);
        if (error !== 1'b1 || tlen !== 8'd1 || busy !== 1'b1 ||
            tavail !== 1'b1) begin
            $display("  ERROR[F2d]: extra byte broke frame");
            errors = errors + 1;
        end
        read_one(2'b00, 1700);
        if (tavail !== 1'b0 || tlen !== 8'd0 || busy !== 1'b0 ||
            error !== 1'b1) begin
            $display("  ERROR[F2e]: frame after extra byte bad read  tavail=%b tlen=%0d busy=%b error=%b",
                     tavail, tlen, busy, error);
            errors = errors + 1;
        end
        // E2 держит error до следующего валидного старта.
        send_frame_pause(f1, 2, -1, 0);
        if (error !== 1'b0 || tlen !== 8'd1 || busy !== 1'b1) begin
            $display("  ERROR[F2f]: valid start did not clear E2");
            errors = errors + 1;
        end
        read_one(2'b00, 1701);
        if (busy !== 1'b0 || tlen !== 8'd0) begin
            $display("  ERROR[F2g]: not free after E2 recovery");
            errors = errors + 1;
        end

        $display("--- F3: E3 (rx_start before full frame) ---");
        do_reset();
        send_beat(1'b1, 8'h06);                   // старый N=7
        send_beat(1'b0, 8'h7E);                   // 1 из 2 байт данных
        repeat (2) @(posedge clk); #1;
        if (error !== 1'b0 || busy !== 1'b1 || tlen !== 8'd7 ||
            tavail !== 1'b1) begin
            $display("  ERROR[F3a]: truncated frame detected early");
            errors = errors + 1;
        end
        // Новый старт N=5 (кадр FRAME_ALLTYPES: 04 1B 00).
        send_beat(1'b1, FRAME_ALLTYPES[7:0]);
        if (error !== 1'b1 || busy !== 1'b1 || tlen !== 8'd5 ||
            tavail !== 1'b0) begin
            $display("  ERROR[F3b]: E3 error=%b busy=%b tlen=%0d tavail=%b",
                     error, busy, tlen, tavail);
            errors = errors + 1;
        end
        send_beat(1'b0, FRAME_ALLTYPES[15:8]);    // байт 0 -> коды 0..3
        if (tavail !== 1'b1 || tlen !== 8'd5 || error !== 1'b1) begin
            $display("  ERROR[F3c]: E3 new frame byte 0 bad state");
            errors = errors + 1;
        end
        for (k = 0; k < 4; k = k + 1) begin
            if (tlen !== 8'd5) begin
                $display("  ERROR[F3d]: tlen=%0d exp=5", tlen);
                errors = errors + 1;
            end
            read_one(code_of(FRAME_ALLTYPES, k), 1800 + k);
        end
        if (tavail !== 1'b0 || busy !== 1'b1 || tlen !== 8'd5) begin
            $display("  ERROR[F3e]: E3 frame partial wrong state");
            errors = errors + 1;
        end
        send_beat(1'b0, FRAME_ALLTYPES[23:16]);
        read_one(code_of(FRAME_ALLTYPES, 4), 1804);
        if (tavail !== 1'b0 || tlen !== 8'd0 || busy !== 1'b0 ||
            error !== 1'b1) begin
            $display("  ERROR[F3f]: E3 error must hold, frame must free  error=%b busy=%b tlen=%0d", error, busy, tlen);
            errors = errors + 1;
        end
        send_frame_pause(f1, 2, -1, 0);
        if (error !== 1'b0) begin
            $display("  ERROR[F3g]: valid start did not clear E3");
            errors = errors + 1;
        end
        read_one(2'b00, 1805);

        // E3 при уже начатом чтении: rd_ptr сбрасывается в 0.
        $display("--- F3b: E3 resets rd_ptr ---");
        do_reset();
        send_beat(1'b1, 8'h0C);                   // N=13
        send_beat(1'b0, 8'hAA);                   // RRRR (4 кода)
        read_one(2'b10, 1810);
        read_one(2'b10, 1811);
        if (tlen !== 8'd13 || busy !== 1'b1 || tavail !== 1'b1) begin
            $display("  ERROR[F3h]: old frame read state bad");
            errors = errors + 1;
        end
        // E3: новый кадр N=5, тот же слот; rd_ptr должен стать 0.
        send_beat(1'b1, FRAME_ALLTYPES[7:0]);
        if (error !== 1'b1 || tlen !== 8'd5 || tavail !== 1'b0 ||
            busy !== 1'b1) begin
            $display("  ERROR[F3i]: E3 restart bad state  error=%b tlen=%0d tavail=%b", error, tlen, tavail);
            errors = errors + 1;
        end
        send_beat(1'b0, FRAME_ALLTYPES[15:8]);
        send_beat(1'b0, FRAME_ALLTYPES[23:16]);
        if (tavail !== 1'b1 || tlen !== 8'd5 || busy !== 1'b1) begin
            $display("  ERROR[F3j]: new frame not ready after E3");
            errors = errors + 1;
        end
        for (k = 0; k < 5; k = k + 1) begin
            if (tlen !== 8'd5) begin
                $display("  ERROR[F3k]: tlen=%0d exp=5", tlen);
                errors = errors + 1;
            end
            read_one(code_of(FRAME_ALLTYPES, k), 1820 + k);
        end
        if (tlen !== 8'd0 || busy !== 1'b0 || tavail !== 1'b0) begin
            $display("  ERROR[F3l]: not free after E3 restarted frame");
            errors = errors + 1;
        end

        $display("--- F4: E4 (both slots busy) ---");
        do_reset();
        send_frame_pause(FRAME_SYN7, 3, -1, 0);    // слот 0
        send_frame_pause(FRAME_SYN9, 4, -1, 0);  // слот 1
        if (error !== 1'b0 || tlen !== 8'd7 || busy !== 1'b1) begin
            $display("  ERROR[F4a]: full slots bad state");
            errors = errors + 1;
        end
        send_beat(1'b1, FRAME_SYN9[7:0]);        // E4: третий кадр
        if (error !== 1'b1 || tlen !== 8'd7 || busy !== 1'b1 ||
            tavail !== 1'b1) begin
            $display("  ERROR[F4b]: E4 error=%b tlen=%0d busy=%b",
                     error, tlen, busy);
            errors = errors + 1;
        end
        // Последующие байты отклонённого кадра -> E2.
        send_beat(1'b0, 8'h00);
        if (error !== 1'b1 || tlen !== 8'd7 || busy !== 1'b1 ||
            tavail !== 1'b1) begin
            $display("  ERROR[F4c]: data after E4 broke frames");
            errors = errors + 1;
        end
        // Ранее принятые кадры должны читаться.
        for (k = 0; k < 7; k = k + 1)
            read_one(code_of(FRAME_SYN7, k), 1900 + k);
        if (tlen !== 8'd9) begin
            $display("  ERROR[F4d]: tlen=%0d exp=9", tlen); errors = errors + 1;
        end
        for (k = 0; k < 9; k = k + 1)
            read_one(code_of(FRAME_SYN9, k), 1900 + k);
        if (tlen !== 8'd0 || busy !== 1'b0 || tavail !== 1'b0 ||
            error !== 1'b1) begin
            $display("  ERROR[F4e]: frames lost/error cleared after E4");
            errors = errors + 1;
        end
        // Валидный старт после освобождения слотов.
        send_frame_pause(FRAME_SYN9, 4, -1, 0);
        if (error !== 1'b0 || tlen !== 8'd9 || busy !== 1'b1) begin
            $display("  ERROR[F4f]: valid start after E4 failed");
            errors = errors + 1;
        end
        for (k = 0; k < 9; k = k + 1)
            read_one(code_of(FRAME_SYN9, k), 1950 + k);
        if (tlen !== 8'd0 || busy !== 1'b0 || error !== 1'b0) begin
            $display("  ERROR[F4g]: not free after E4 recovery");
            errors = errors + 1;
        end

        $display("--- F5: E5 (rx_start without rx_en) ---");
        do_reset();
        // E5 на idle: старт не происходит.
        @(posedge clk); #1;
        rx_start = 1'b1;
        rx_en    = 1'b0;
        rx_data  = 8'h06;
        @(posedge clk); #1;
        rx_start = 1'b0;
        rx_data  = 8'h00;
        if (error !== 1'b1 || busy !== 1'b0 || tlen !== 8'd0 ||
            tavail !== 1'b0) begin
            $display("  ERROR[F5a]: E5 idle error=%b busy=%b tlen=%0d",
                     error, busy, tlen);
            errors = errors + 1;
        end
        send_beat(1'b1, 8'h00);                   // валидный старт N=1
        if (error !== 1'b0 || tlen !== 8'd1 || busy !== 1'b1) begin
            $display("  ERROR[F5b]: valid start did not clear E5");
            errors = errors + 1;
        end
        send_beat(1'b0, 8'h00);
        read_one(2'b00, 2000);
        if (busy !== 1'b0 || tlen !== 8'd0) begin
            $display("  ERROR[F5c]: not free after E5 recovery");
            errors = errors + 1;
        end

        // E5 во время частичного кадра: кадр продолжается.
        do_reset();
        send_beat(1'b1, FRAME_SYN7[7:0]);       // N=7
        send_beat(1'b0, FRAME_SYN7[15:8]);      // байт 0
        if (error !== 1'b0 || tlen !== 8'd7 || busy !== 1'b1 ||
            tavail !== 1'b1) begin
            $display("  ERROR[F5d]: partial before E5 bad state");
            errors = errors + 1;
        end
        @(posedge clk); #1;
        rx_start = 1'b1;
        rx_en    = 1'b0;
        rx_data  = 8'h00;
        @(posedge clk); #1;
        rx_start = 1'b0;
        rx_data  = 8'h00;
        if (error !== 1'b1 || tlen !== 8'd7 || busy !== 1'b1 ||
            tavail !== 1'b1) begin
            $display("  ERROR[F5e]: E5 broke active frame  error=%b tlen=%0d busy=%b tavail=%b",
                     error, tlen, busy, tavail);
            errors = errors + 1;
        end
        send_beat(1'b0, FRAME_SYN7[23:16]);     // последний байт кадра
        if (error !== 1'b1 || tlen !== 8'd7 || busy !== 1'b1 ||
            tavail !== 1'b1) begin
            $display("  ERROR[F5f]: frame not completed after E5");
            errors = errors + 1;
        end
        for (k = 0; k < 7; k = k + 1) begin
            if (tlen !== 8'd7) begin
                $display("  ERROR[F5g]: tlen=%0d exp=7", tlen);
                errors = errors + 1;
            end
            read_one(code_of(FRAME_SYN7, k), 2100 + k);
        end
        if (tlen !== 8'd0 || busy !== 1'b0 || tavail !== 1'b0 ||
            error !== 1'b1) begin
            $display("  ERROR[F5h]: bad state after E5 frame read");
            errors = errors + 1;
        end
        // Сброс error валидным стартом.
        send_frame_pause(f1, 2, -1, 0);
        if (error !== 1'b0) begin
            $display("  ERROR[F5i]: valid start did not clear E5");
            errors = errors + 1;
        end
        read_one(2'b00, 2107);

        // ------------------------------------------------------------------
        // G. Сброс error и состояния по rst
        // ------------------------------------------------------------------
        $display("--- G: reset clears error and state ---");
        do_reset();
        send_beat(1'b1, 8'h06);                   // активный кадр N=7
        send_beat(1'b0, 8'h7E);
        @(posedge clk); #1;
        rx_start = 1'b1;
        rx_en    = 1'b0;
        rx_data  = 8'h00;
        @(posedge clk); #1;
        rx_start = 1'b0;
        if (error !== 1'b1 || busy !== 1'b1 || tlen !== 8'd7) begin
            $display("  ERROR[G1]: setup before reset bad");
            errors = errors + 1;
        end
        rst      = 1'b1;
        rx_start = 1'b0;
        rx_en    = 1'b0;
        rx_data  = 8'h00;
        rd       = 1'b0;
        repeat (3) @(posedge clk); #1;
        if (error !== 1'b0 || busy !== 1'b0 || tlen !== 8'd0 ||
            tavail !== 1'b0) begin
            $display("  ERROR[G2]: rst did not clear error/state  error=%b busy=%b tlen=%0d tavail=%b",
                     error, busy, tlen, tavail);
            errors = errors + 1;
        end
        rst   = 1'b0;
        repeat (10) @(posedge clk); #1;
        if (error !== 1'b0 || busy !== 1'b0 || tlen !== 8'd0 ||
            tavail !== 1'b0) begin
            $display("  ERROR[G3]: state after reset wrong");
            errors = errors + 1;
        end
        run_full(FRAME_SYN7, 3, 7, 21);

        // ------------------------------------------------------------------
        // H. Структурно-повреждённые TCode: транспорт их принимает
        // ------------------------------------------------------------------
        $display("--- H: structural malformed TCode accepted by transport ---");
        do_reset();
        // 14*F (N=14)
        run_full(pack_all(14, 2'b00), 5, 14, 31);
        // 2*F (N=2)
        run_full(pack_all(2, 2'b00), 2, 2, 32);
        // 28*B (N=28, последний тип не F)
        f28b = pack_all(28, 2'b11);
        run_full(f28b, 8, 28, 33);
        // N=1 с лишним F: типы F,F,F (N=3)
        run_full(pack_all(3, 2'b00), 2, 3, 34);

        // ------------------------------------------------------------------
        // Итог
        // ------------------------------------------------------------------
        $display("\n=== Summary ===");
        $display("Errors: %0d", errors);
        if (errors == 0) begin
            $display("TEST PASSED");
            rx_start = 1'b0;
            rx_en    = 1'b0;
            rd       = 1'b0;
            repeat (10) @(posedge clk);
            $finish;
        end else begin
            $display("TEST FAILED");
            $fatal(1, "tcode_regression_tb: %0d errors", errors);
        end
    end

    // ------------------------------------------------------------------
    // VCD
    // ------------------------------------------------------------------
    initial begin
        $dumpfile("build/tcode_regression_tb.vcd");
        $dumpvars(0, tcode_regression_tb);
    end

endmodule
