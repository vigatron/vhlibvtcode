`timescale 1ns/1ps

// ===========================================================================
// autoenum_regression_tb — регрессия DUT autoenum.
//   * все типы F/L/R/B, граничные N=1,2,60;
//   * максимальная глубина layer=60 и максимальный стек (29);
//   * паузы tavail=0 (до первого кода и между кодами);
//   * back-to-back кадры, сброс rst в середине построения;
//   * N=0/N>60 и повреждённые последовательности: error, дренаж, done=0;
//   * повторный корректный вектор после error;
//   * измерение латентности для N=60.
// DUT: src/autoenum.v, src/sport_ram_2k.v. TB: SystemVerilog-2012.
// ===========================================================================
module autoenum_regression_tb;

    logic        clk;
    logic        rst;

    logic [7:0]  tlen;
    logic        tavail;
    logic [1:0]  code;
    wire         rd;

    wire         wr_en;
    wire  [8:0]  wr_addr;
    wire  [31:0] wr_data;

    wire         sp_we;
    wire  [8:0]  sp_addr;
    wire  [31:0] sp_wdata;
    wire  [31:0] sp_rdata;

    wire         busy;
    wire         done;
    wire         error;

    autoenum dut (
        .clk      (clk),
        .rst      (rst),
        .tlen     (tlen),
        .tavail   (tavail),
        .code     (code),
        .rd       (rd),
        .wr_en    (wr_en),
        .wr_addr  (wr_addr),
        .wr_data  (wr_data),
        .sp_we    (sp_we),
        .sp_addr  (sp_addr),
        .sp_wdata (sp_wdata),
        .sp_rdata (sp_rdata),
        .busy     (busy),
        .done     (done),
        .error    (error)
    );

    SPORT_RAM_2K u_sp (
        .clk   (clk),
        .we    (sp_we),
        .addr  (sp_addr),
        .wdata (sp_wdata),
        .rdata (sp_rdata)
    );

    // ------------------------------------------------------------------
    // Отладочные шины для gtkwave
    // ------------------------------------------------------------------
    wire [3:0]  dbg_state    = dut.state;
    wire [7:0]  dbg_n        = dut.n;
    wire [6:0]  dbg_rootidx  = dut.rootidx;
    wire [6:0]  dbg_sizesyms = dut.sizesyms;
    wire [6:0]  dbg_alloc    = dut.alloc;
    wire [6:0]  dbg_leafc    = dut.leafc;
    wire [6:0]  dbg_cur      = dut.cur;
    wire [5:0]  dbg_layer    = dut.layer;
    wire [6:0]  dbg_up       = dut.up;
    wire [6:0]  dbg_lch      = dut.lch;
    wire [6:0]  dbg_rch      = dut.rch;
    wire [9:0]  dbg_sp       = dut.sp;
    wire [7:0]  dbg_req_cnt  = dut.req_cnt;
    wire [7:0]  dbg_use_cnt  = dut.use_cnt;
    wire        dbg_code_rdy = dut.code_rdy;

    initial clk = 1'b0;
    always #3.76 clk = ~clk;   // 133 МГц

    initial begin
        #2000000;
        $display("[ERROR] Testbench timeout!");
        $finish;
    end

    integer errors;

    // ------------------------------------------------------------------
    // Эталонные деревья синтетических валидных векторов
    // ------------------------------------------------------------------
    localparam integer NVEC = 5;
    localparam integer TOTAL_WORDS = 261;
    logic [127:0] frame_mem [0:NVEC-1];
    integer       n_mem     [0:NVEC-1];
    integer       off_mem   [0:NVEC-1];
    integer       size_mem  [0:NVEC-1];
    logic [31:0]  exp_words [0:TOTAL_WORDS-1];

    initial begin
        // N=1 F
        frame_mem[0] = 128'h00000000000000000000000000000000; n_mem[0] = 1; off_mem[0] = 0; size_mem[0] = 3;
        // N=2 LF
        frame_mem[1] = 128'h00000000000000000000000000004001; n_mem[1] = 2; off_mem[1] = 3; size_mem[1] = 5;
        // N=5 LRBFF
        frame_mem[2] = 128'h00000000000000000000000000006C04; n_mem[2] = 5; off_mem[2] = 8; size_mem[2] = 11;
        // N=60 maxdepth L^59 F
        frame_mem[3] = 128'h5455555555555555555555555555553B; n_mem[3] = 60; off_mem[3] = 19; size_mem[3] = 121;
        // N=60 maxstack R B^29 F^30
        frame_mem[4] = 128'h00000000000000F0FFFFFFFFFFFFBF3B; n_mem[4] = 60; off_mem[4] = 140; size_mem[4] = 121;
        exp_words[0] = 32'h01020000;
        exp_words[1] = 32'h01020000;
        exp_words[2] = 32'h00000100;
        exp_words[3] = 32'h01040000;
        exp_words[4] = 32'h02030000;
        exp_words[5] = 32'h02030000;
        exp_words[6] = 32'h01040201;
        exp_words[7] = 32'h00000003;
        exp_words[8] = 32'h010A0000;
        exp_words[9] = 32'h02090000;
        exp_words[10] = 32'h04070000;
        exp_words[11] = 32'h04070000;
        exp_words[12] = 32'h04060000;
        exp_words[13] = 32'h04060000;
        exp_words[14] = 32'h03080504;
        exp_words[15] = 32'h03080302;
        exp_words[16] = 32'h02090607;
        exp_words[17] = 32'h010A0801;
        exp_words[18] = 32'h00000009;
        exp_words[19] = 32'h01780000;
        exp_words[20] = 32'h02770000;
        exp_words[21] = 32'h03760000;
        exp_words[22] = 32'h04750000;
        exp_words[23] = 32'h05740000;
        exp_words[24] = 32'h06730000;
        exp_words[25] = 32'h07720000;
        exp_words[26] = 32'h08710000;
        exp_words[27] = 32'h09700000;
        exp_words[28] = 32'h0A6F0000;
        exp_words[29] = 32'h0B6E0000;
        exp_words[30] = 32'h0C6D0000;
        exp_words[31] = 32'h0D6C0000;
        exp_words[32] = 32'h0E6B0000;
        exp_words[33] = 32'h0F6A0000;
        exp_words[34] = 32'h10690000;
        exp_words[35] = 32'h11680000;
        exp_words[36] = 32'h12670000;
        exp_words[37] = 32'h13660000;
        exp_words[38] = 32'h14650000;
        exp_words[39] = 32'h15640000;
        exp_words[40] = 32'h16630000;
        exp_words[41] = 32'h17620000;
        exp_words[42] = 32'h18610000;
        exp_words[43] = 32'h19600000;
        exp_words[44] = 32'h1A5F0000;
        exp_words[45] = 32'h1B5E0000;
        exp_words[46] = 32'h1C5D0000;
        exp_words[47] = 32'h1D5C0000;
        exp_words[48] = 32'h1E5B0000;
        exp_words[49] = 32'h1F5A0000;
        exp_words[50] = 32'h20590000;
        exp_words[51] = 32'h21580000;
        exp_words[52] = 32'h22570000;
        exp_words[53] = 32'h23560000;
        exp_words[54] = 32'h24550000;
        exp_words[55] = 32'h25540000;
        exp_words[56] = 32'h26530000;
        exp_words[57] = 32'h27520000;
        exp_words[58] = 32'h28510000;
        exp_words[59] = 32'h29500000;
        exp_words[60] = 32'h2A4F0000;
        exp_words[61] = 32'h2B4E0000;
        exp_words[62] = 32'h2C4D0000;
        exp_words[63] = 32'h2D4C0000;
        exp_words[64] = 32'h2E4B0000;
        exp_words[65] = 32'h2F4A0000;
        exp_words[66] = 32'h30490000;
        exp_words[67] = 32'h31480000;
        exp_words[68] = 32'h32470000;
        exp_words[69] = 32'h33460000;
        exp_words[70] = 32'h34450000;
        exp_words[71] = 32'h35440000;
        exp_words[72] = 32'h36430000;
        exp_words[73] = 32'h37420000;
        exp_words[74] = 32'h38410000;
        exp_words[75] = 32'h39400000;
        exp_words[76] = 32'h3A3F0000;
        exp_words[77] = 32'h3B3E0000;
        exp_words[78] = 32'h3C3D0000;
        exp_words[79] = 32'h3C3D0000;
        exp_words[80] = 32'h3B3E3C3B;
        exp_words[81] = 32'h3A3F3A3D;
        exp_words[82] = 32'h3940393E;
        exp_words[83] = 32'h3841383F;
        exp_words[84] = 32'h37423740;
        exp_words[85] = 32'h36433641;
        exp_words[86] = 32'h35443542;
        exp_words[87] = 32'h34453443;
        exp_words[88] = 32'h33463344;
        exp_words[89] = 32'h32473245;
        exp_words[90] = 32'h31483146;
        exp_words[91] = 32'h30493047;
        exp_words[92] = 32'h2F4A2F48;
        exp_words[93] = 32'h2E4B2E49;
        exp_words[94] = 32'h2D4C2D4A;
        exp_words[95] = 32'h2C4D2C4B;
        exp_words[96] = 32'h2B4E2B4C;
        exp_words[97] = 32'h2A4F2A4D;
        exp_words[98] = 32'h2950294E;
        exp_words[99] = 32'h2851284F;
        exp_words[100] = 32'h27522750;
        exp_words[101] = 32'h26532651;
        exp_words[102] = 32'h25542552;
        exp_words[103] = 32'h24552453;
        exp_words[104] = 32'h23562354;
        exp_words[105] = 32'h22572255;
        exp_words[106] = 32'h21582156;
        exp_words[107] = 32'h20592057;
        exp_words[108] = 32'h1F5A1F58;
        exp_words[109] = 32'h1E5B1E59;
        exp_words[110] = 32'h1D5C1D5A;
        exp_words[111] = 32'h1C5D1C5B;
        exp_words[112] = 32'h1B5E1B5C;
        exp_words[113] = 32'h1A5F1A5D;
        exp_words[114] = 32'h1960195E;
        exp_words[115] = 32'h1861185F;
        exp_words[116] = 32'h17621760;
        exp_words[117] = 32'h16631661;
        exp_words[118] = 32'h15641562;
        exp_words[119] = 32'h14651463;
        exp_words[120] = 32'h13661364;
        exp_words[121] = 32'h12671265;
        exp_words[122] = 32'h11681166;
        exp_words[123] = 32'h10691067;
        exp_words[124] = 32'h0F6A0F68;
        exp_words[125] = 32'h0E6B0E69;
        exp_words[126] = 32'h0D6C0D6A;
        exp_words[127] = 32'h0C6D0C6B;
        exp_words[128] = 32'h0B6E0B6C;
        exp_words[129] = 32'h0A6F0A6D;
        exp_words[130] = 32'h0970096E;
        exp_words[131] = 32'h0871086F;
        exp_words[132] = 32'h07720770;
        exp_words[133] = 32'h06730671;
        exp_words[134] = 32'h05740572;
        exp_words[135] = 32'h04750473;
        exp_words[136] = 32'h03760374;
        exp_words[137] = 32'h02770275;
        exp_words[138] = 32'h01780176;
        exp_words[139] = 32'h00000077;
        exp_words[140] = 32'h01780000;
        exp_words[141] = 32'h1F5A0000;
        exp_words[142] = 32'h1F5A0000;
        exp_words[143] = 32'h1F590000;
        exp_words[144] = 32'h1F590000;
        exp_words[145] = 32'h1E580000;
        exp_words[146] = 32'h1E580000;
        exp_words[147] = 32'h1D570000;
        exp_words[148] = 32'h1D570000;
        exp_words[149] = 32'h1C560000;
        exp_words[150] = 32'h1C560000;
        exp_words[151] = 32'h1B550000;
        exp_words[152] = 32'h1B550000;
        exp_words[153] = 32'h1A540000;
        exp_words[154] = 32'h1A540000;
        exp_words[155] = 32'h19530000;
        exp_words[156] = 32'h19530000;
        exp_words[157] = 32'h18520000;
        exp_words[158] = 32'h18520000;
        exp_words[159] = 32'h17510000;
        exp_words[160] = 32'h17510000;
        exp_words[161] = 32'h16500000;
        exp_words[162] = 32'h16500000;
        exp_words[163] = 32'h154F0000;
        exp_words[164] = 32'h154F0000;
        exp_words[165] = 32'h144E0000;
        exp_words[166] = 32'h144E0000;
        exp_words[167] = 32'h134D0000;
        exp_words[168] = 32'h134D0000;
        exp_words[169] = 32'h124C0000;
        exp_words[170] = 32'h124C0000;
        exp_words[171] = 32'h114B0000;
        exp_words[172] = 32'h114B0000;
        exp_words[173] = 32'h104A0000;
        exp_words[174] = 32'h104A0000;
        exp_words[175] = 32'h0F490000;
        exp_words[176] = 32'h0F490000;
        exp_words[177] = 32'h0E480000;
        exp_words[178] = 32'h0E480000;
        exp_words[179] = 32'h0D470000;
        exp_words[180] = 32'h0D470000;
        exp_words[181] = 32'h0C460000;
        exp_words[182] = 32'h0C460000;
        exp_words[183] = 32'h0B450000;
        exp_words[184] = 32'h0B450000;
        exp_words[185] = 32'h0A440000;
        exp_words[186] = 32'h0A440000;
        exp_words[187] = 32'h09430000;
        exp_words[188] = 32'h09430000;
        exp_words[189] = 32'h08420000;
        exp_words[190] = 32'h08420000;
        exp_words[191] = 32'h07410000;
        exp_words[192] = 32'h07410000;
        exp_words[193] = 32'h06400000;
        exp_words[194] = 32'h06400000;
        exp_words[195] = 32'h053F0000;
        exp_words[196] = 32'h053F0000;
        exp_words[197] = 32'h043E0000;
        exp_words[198] = 32'h043E0000;
        exp_words[199] = 32'h033D0000;
        exp_words[200] = 32'h033D0000;
        exp_words[201] = 32'h02773C3B;
        exp_words[202] = 32'h03763A39;
        exp_words[203] = 32'h04753837;
        exp_words[204] = 32'h05743635;
        exp_words[205] = 32'h06733433;
        exp_words[206] = 32'h07723231;
        exp_words[207] = 32'h0871302F;
        exp_words[208] = 32'h09702E2D;
        exp_words[209] = 32'h0A6F2C2B;
        exp_words[210] = 32'h0B6E2A29;
        exp_words[211] = 32'h0C6D2827;
        exp_words[212] = 32'h0D6C2625;
        exp_words[213] = 32'h0E6B2423;
        exp_words[214] = 32'h0F6A2221;
        exp_words[215] = 32'h1069201F;
        exp_words[216] = 32'h11681E1D;
        exp_words[217] = 32'h12671C1B;
        exp_words[218] = 32'h13661A19;
        exp_words[219] = 32'h14651817;
        exp_words[220] = 32'h15641615;
        exp_words[221] = 32'h16631413;
        exp_words[222] = 32'h17621211;
        exp_words[223] = 32'h1861100F;
        exp_words[224] = 32'h19600E0D;
        exp_words[225] = 32'h1A5F0C0B;
        exp_words[226] = 32'h1B5E0A09;
        exp_words[227] = 32'h1C5D0807;
        exp_words[228] = 32'h1D5C0605;
        exp_words[229] = 32'h1E5B0403;
        exp_words[230] = 32'h1E5B0201;
        exp_words[231] = 32'h1D5C595A;
        exp_words[232] = 32'h1C5D585B;
        exp_words[233] = 32'h1B5E575C;
        exp_words[234] = 32'h1A5F565D;
        exp_words[235] = 32'h1960555E;
        exp_words[236] = 32'h1861545F;
        exp_words[237] = 32'h17625360;
        exp_words[238] = 32'h16635261;
        exp_words[239] = 32'h15645162;
        exp_words[240] = 32'h14655063;
        exp_words[241] = 32'h13664F64;
        exp_words[242] = 32'h12674E65;
        exp_words[243] = 32'h11684D66;
        exp_words[244] = 32'h10694C67;
        exp_words[245] = 32'h0F6A4B68;
        exp_words[246] = 32'h0E6B4A69;
        exp_words[247] = 32'h0D6C496A;
        exp_words[248] = 32'h0C6D486B;
        exp_words[249] = 32'h0B6E476C;
        exp_words[250] = 32'h0A6F466D;
        exp_words[251] = 32'h0970456E;
        exp_words[252] = 32'h0871446F;
        exp_words[253] = 32'h07724370;
        exp_words[254] = 32'h06734271;
        exp_words[255] = 32'h05744172;
        exp_words[256] = 32'h04754073;
        exp_words[257] = 32'h03763F74;
        exp_words[258] = 32'h02773E75;
        exp_words[259] = 32'h01783D76;
        exp_words[260] = 32'h00007700;
    end

    // Повреждённые последовательности (валидный транспортный кадр)
    // alloc overflow B^4 (N=4)
    localparam [127:0] DMG_ALLOC = 128'h0000000000000000000000000000FF03;
    localparam integer DMG_ALLOC_N = 4;
    // early F F^3 (N=3)
    localparam [127:0] DMG_EARLYF = 128'h00000000000000000000000000000002;
    localparam integer DMG_EARLYF_N = 3;
    // early final LFL (N=3)
    localparam [127:0] DMG_LFL = 128'h00000000000000000000000000004402;
    localparam integer DMG_LFL_N = 3;

    // ------------------------------------------------------------------
    // Модель источника кодов
    // ------------------------------------------------------------------
    logic         src_active;
    logic [127:0] src_frame;
    integer       src_n;
    integer       src_k;
    integer       src_gap;
    integer       pause_between;
    integer       pause_events;

    logic [7:0]   tlen_r;
    logic         tavail_r;
    logic [1:0]   code_r;

    function automatic [1:0] frame_code(input [127:0] f, input integer k);
        logic [7:0] b;
        begin
            b = f[8*(1 + (k >> 2)) +: 8];
            frame_code = (b >> ((3 - (k % 4)) * 2)) & 2'b11;
        end
    endfunction

    always @(posedge clk) begin
        if (rst) begin
            src_active   <= 1'b0;
            tlen_r       <= 8'd0;
            tavail_r     <= 1'b0;
            code_r       <= 2'b00;
            src_k        <= 0;
            src_gap      <= 0;
        end else if (src_active) begin
            if (src_gap > 0) begin
                src_gap <= src_gap - 1;
                if (src_gap == 1) begin
                    tavail_r <= 1'b1;
                end
            end
            if (rd && tavail_r) begin
                code_r <= frame_code(src_frame, src_k);
                if ((src_k + 1) < src_n) begin
                    src_k <= src_k + 1;
                    if (pause_between > 0) begin
                        tavail_r     <= 1'b0;
                        src_gap      <= pause_between;
                        pause_events <= pause_events + 1;
                    end else begin
                        tavail_r <= 1'b1;
                    end
                end else begin
                    src_k      <= src_k + 1;
                    tavail_r   <= 1'b0;
                    tlen_r     <= 8'd0;
                    src_active <= 1'b0;
                end
            end
        end
    end

    assign tlen   = tlen_r;
    assign tavail = tavail_r;
    assign code   = code_r;

    // ------------------------------------------------------------------
    // Перехват записей hufftbl и контрольные мониторы
    // ------------------------------------------------------------------
    logic [31:0] cap_mem  [0:255];
    logic        cap_seen [0:255];
    integer      cap_cnt;
    logic        cap_dup;
    logic        capture_en;
    integer      done_count;
    logic        done_d;

    always @(posedge clk) begin
        if (!rst && capture_en && wr_en) begin
            if (wr_addr > 9'd255) begin
                cap_dup = 1'b1;
            end else if (cap_seen[wr_addr]) begin
                cap_dup = 1'b1;
            end else begin
                cap_seen[wr_addr] = 1'b1;
                cap_mem[wr_addr]  = wr_data;
                cap_cnt = cap_cnt + 1;
            end
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            done_d <= 1'b0;
        end else begin
            if (done) begin
                done_count = done_count + 1;
                if (done_d) begin
                    $display("  ERROR: done длительностью > 1 такта");
                    errors = errors + 1;
                end
            end
            if (rd && !tavail) begin
                $display("  ERROR: rd=1 при tavail=0");
                errors = errors + 1;
            end
            done_d <= done;
        end
    end

    task automatic clear_capture;
        integer i;
        begin
            capture_en = 1'b0;
            cap_cnt    = 0;
            cap_dup    = 1'b0;
            for (i = 0; i < 256; i = i + 1) begin
                cap_seen[i] = 1'b0;
                cap_mem[i]  = 32'd0;
            end
        end
    endtask

    task automatic src_start_now(input [127:0] f, input integer n,
                                 input integer pre_delay, input integer gap);
        begin
            src_frame     = f;
            src_n         = n;
            src_k         = 0;
            pause_between = gap;
            tlen_r        = n[7:0];
            code_r        = frame_code(f, 0);
            src_active    = 1'b1;
            if (pre_delay > 0) begin
                tavail_r = 1'b0;
                src_gap  = pre_delay;
            end else begin
                tavail_r = 1'b1;
                src_gap  = 0;
            end
        end
    endtask

    task automatic src_start(input [127:0] f, input integer n,
                             input integer pre_delay, input integer gap);
        begin
            @(posedge clk); #1;
            src_start_now(f, n, pre_delay, gap);
        end
    endtask

    task automatic wait_done(input integer maxcyc, output integer lat,
                             output integer timeout);
        integer c;
        begin
            c = 0;
            // Дать DUT один такт на захват старта (сброс error/переход S_GET).
            @(posedge clk); #1;
            c = 1;
            while ((done !== 1'b1) && (error !== 1'b1) && (c < maxcyc)) begin
                @(posedge clk); #1;
                c = c + 1;
            end
            // Если пойман S_DONE, пропустить такт импульса (монитор done_count).
            if (done === 1'b1) begin
                @(posedge clk); #1;
                c = c + 1;
            end
            lat = c;
            timeout = (c >= maxcyc);
        end
    endtask

    task automatic check_capture(input integer v, input integer tag,
                                 input integer lat);
        integer a, exp_total;
        begin
            exp_total = (2 * n_mem[v]) + 1;
            if (cap_dup) begin
                $display("  ERROR[%0d]: повтор/адрес вне дерева", tag);
                errors = errors + 1;
            end
            if (cap_cnt !== exp_total) begin
                $display("  ERROR[%0d]: записей %0d, ожидалось %0d",
                         tag, cap_cnt, exp_total);
                errors = errors + 1;
            end
            for (a = 0; a < exp_total; a = a + 1) begin
                if (!cap_seen[a]) begin
                    $display("  ERROR[%0d]: узел %0d не записан", tag, a);
                    errors = errors + 1;
                end else if (cap_mem[a] !== exp_words[off_mem[v] + a]) begin
                    $display("  ERROR[%0d]: узел %0d = %08h, ожидалось %08h",
                             tag, a, cap_mem[a], exp_words[off_mem[v] + a]);
                    errors = errors + 1;
                end
            end
            if (error !== 1'b0) begin
                $display("  ERROR[%0d]: error=1 на валидном векторе", tag);
                errors = errors + 1;
            end
            if (done_count !== 1) begin
                $display("  ERROR[%0d]: импульсов done=%0d, ожидался 1",
                         tag, done_count);
                errors = errors + 1;
            end
            if (busy !== 1'b0) begin
                $display("  ERROR[%0d]: busy=1 после done", tag);
                errors = errors + 1;
            end
            $display("  [%0d] N=%0d, узлов=%0d, latency=%0d OK",
                     tag, n_mem[v], exp_total, lat);
        end
    endtask

    task automatic run_valid(input integer v, input integer pre, input integer gap,
                             input integer tag, output integer lat);
        integer timeout;
        begin
            clear_capture();
            capture_en  = 1'b1;
            done_count  = 0;
            pause_events = 0;
            src_start(frame_mem[v], n_mem[v], pre, gap);
            wait_done(3000, lat, timeout);
            if (timeout) begin
                $display("  ERROR[%0d]: timeout", tag);
                errors = errors + 1;
            end
            check_capture(v, tag, lat);
            capture_en = 1'b0;
        end
    endtask

    task automatic run_damaged(input [127:0] f, input integer n, input integer tag);
        integer c;
        begin
            clear_capture();
            capture_en = 1'b1;
            done_count = 0;
            done_d     = 1'b0;
            src_start(f, n, 0, 0);
            c = 0;
            while ((error !== 1'b1) && (c < 3000)) begin
                @(posedge clk);
                c = c + 1;
            end
            #1;
            if (error !== 1'b1) begin
                $display("  ERROR[%0d]: нет error", tag);
                errors = errors + 1;
            end
            if (busy !== 1'b0) begin
                $display("  ERROR[%0d]: busy=1 при error", tag);
                errors = errors + 1;
            end
            if (done_count !== 0) begin
                $display("  ERROR[%0d]: done при повреждённой последовательности", tag);
                errors = errors + 1;
            end
            if (wr_en || sp_we || rd) begin
                $display("  ERROR[%0d]: активные выходы после error", tag);
                errors = errors + 1;
            end
            if ((src_active !== 1'b0) || (src_k !== src_n) ||
                (tavail_r !== 1'b0) || (tlen_r !== 8'd0)) begin
                $display("  ERROR[%0d]: дренаж не завершён (k=%0d/%0d)",
                         tag, src_k, src_n);
                errors = errors + 1;
            end
            capture_en = 1'b0;
            $display("  [%0d] damaged N=%0d -> error, дренаж OK", tag, n);
        end
    endtask

    task automatic test_invalid_n(input [7:0] bad, input integer tag);
        begin
            clear_capture();
            capture_en = 1'b1;
            done_count = 0;
            @(posedge clk); #1;
            tlen_r    = bad;
            tavail_r  = 1'b1;
            src_active = 1'b0;
            @(posedge clk); #1;
            tavail_r  = 1'b0;
            tlen_r    = 8'd0;
            if (error !== 1'b1) begin
                $display("  ERROR[%0d]: N=%0d, нет error", tag, bad);
                errors = errors + 1;
            end
            repeat (3) @(posedge clk); #1;
            if (busy !== 1'b0 || done_count !== 0 || error !== 1'b1 ||
                cap_cnt !== 0) begin
                $display("  ERROR[%0d]: N=%0d, неверный статус", tag, bad);
                errors = errors + 1;
            end
            capture_en = 1'b0;
            $display("  [%0d] N=%0d -> error без старта OK", tag, bad);
        end
    endtask

    integer lat, timeout, lat_max, pre, gap;
    initial begin
        errors        = 0;
        rst           = 1'b1;
        tlen_r        = 8'd0;
        tavail_r      = 1'b0;
        code_r        = 2'b00;
        src_active    = 1'b0;
        src_gap       = 0;
        pause_between = 0;
        pause_events  = 0;
        capture_en    = 1'b0;
        done_count    = 0;
        done_d        = 1'b0;
        repeat (5) @(negedge clk);
        rst = 1'b0;
        repeat (10) @(posedge clk); #1;

        // 1. Валидные синтетические векторы (включая N=1, N=2, N=60).
        $display("== Валидные векторы ==");
        for (pre = 0; pre < NVEC; pre = pre + 1) begin
            run_valid(pre, 0, 0, 100 + pre, lat);
            if (pre == 4) begin
                lat_max = lat;
                $display("  LATENCY N=60 (maxstack): %0d тактов", lat);
                if (lat > 330) begin
                    $display("  ERROR: latency %0d > 330", lat);
                    errors = errors + 1;
                end
            end
            @(posedge clk); #1;
        end

        // 2. Паузы tavail=0 (до первого кода и между кодами).
        $display("== Паузы tavail ==");
        run_valid(2, 5, 3, 201, lat);
        if (pause_events == 0) begin
            $display("  ERROR: паузы не моделировались");
            errors = errors + 1;
        end
        @(posedge clk); #1;

        // 3. Back-to-back: новый кадр сразу после done.
        $display("== Back-to-back ==");
        clear_capture();
        capture_en = 1'b1;
        done_count = 0;
        src_start(frame_mem[1], n_mem[1], 0, 0);
        wait_done(3000, lat, timeout);
        check_capture(1, 301, lat);
        // Сразу после done стартуем следующий кадр без пауз.
        clear_capture();
        capture_en = 1'b1;
        done_count = 0;
        done_d     = 1'b0;
        src_start_now(frame_mem[2], n_mem[2], 0, 0);
        wait_done(3000, lat, timeout);
        check_capture(2, 302, lat);
        capture_en = 1'b0;
        @(posedge clk); #1;

        // 4. Сброс rst в середине построения.
        $display("== Сброс rst в середине ==");
        clear_capture();
        capture_en = 1'b1;
        done_count = 0;
        src_start(frame_mem[3], n_mem[3], 0, 0);
        repeat (25) @(posedge clk); #1;
        if (busy !== 1'b1) begin
            $display("  ERROR: busy=0 в середине построения");
            errors = errors + 1;
        end
        rst = 1'b1;
        @(posedge clk); #1;
        if (busy || done || error || wr_en || sp_we || rd) begin
            $display("  ERROR: выходы не сброшены при rst");
            errors = errors + 1;
        end
        repeat (2) @(posedge clk); #1;
        rst = 1'b0;
        repeat (3) @(posedge clk); #1;
        clear_capture();
        capture_en = 1'b1;
        done_count = 0;
        done_d     = 1'b0;
        src_start(frame_mem[0], n_mem[0], 0, 0);
        wait_done(3000, lat, timeout);
        check_capture(0, 401, lat);
        capture_en = 1'b0;
        $display("  [401] восстановление после rst OK");
        @(posedge clk); #1;

        // 5. Защитная проверка N=0 и N>60.
        $display("== Некорректные N ==");
        test_invalid_n(8'd0, 501);
        @(posedge clk); #1;
        test_invalid_n(8'd61, 502);
        @(posedge clk); #1;
        // Валидный старт после error сбрасывает error.
        run_valid(0, 0, 0, 503, lat);
        @(posedge clk); #1;

        // 6. Повреждённые последовательности + дренаж.
        $display("== Повреждённые последовательности ==");
        run_damaged(DMG_ALLOC, DMG_ALLOC_N, 601);
        @(posedge clk); #1;
        rst = 1'b1;
        repeat (2) @(posedge clk); #1;
        rst = 1'b0;
        repeat (3) @(posedge clk); #1;
        run_damaged(DMG_EARLYF, DMG_EARLYF_N, 602);
        @(posedge clk); #1;
        rst = 1'b1;
        repeat (2) @(posedge clk); #1;
        rst = 1'b0;
        repeat (3) @(posedge clk); #1;
        run_damaged(DMG_LFL, DMG_LFL_N, 603);
        @(posedge clk); #1;

        // 7. Повторный корректный вектор после error: error сбрасывается.
        $display("== Восстановление после error ==");
        run_valid(0, 0, 0, 701, lat);
        @(posedge clk); #1;

        repeat (10) @(posedge clk);
        if (errors == 0) begin
            $display("TEST PASSED");
        end else begin
            $display("TEST FAILED: errors=%0d", errors);
            $fatal(1, "autoenum regression failed");
        end
        $finish;
    end

    initial begin
        $dumpfile("build/autoenum_regression_tb.vcd");
        $dumpvars(0, autoenum_regression_tb);
    end

endmodule
