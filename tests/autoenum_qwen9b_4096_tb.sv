`timescale 1ns/1ps

// ===========================================================================
// autoenum_qwen9b_4096_tb — 8 реальных TCode группы «qwen3.5-9b-vec-4096».
// Источник: docs/HuffmanTree.md, docs/tcode_qwen9b_4096.md.
// Проверяется запись ровно 2N+1 узлов через wr_*, совпадение с эталонными
// деревьями, busy/done/error и запрет rd при tavail=0.
// DUT: src/autoenum.v, src/sport_ram_2k.v. TB: SystemVerilog-2012.
// ===========================================================================
module autoenum_qwen9b_4096_tb;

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

    // ------------------------------------------------------------------
    // Дерево: кодирование состояний autoenum (из src/autoenum.v) и
    // вспомогательные задачи вывода (задача 11_autoenum_tree_dump).
    // ------------------------------------------------------------------
    localparam [3:0] ST_F_WR_CUR   = 4'd2;
    localparam [3:0] ST_F_WR_LEAF0 = 4'd3;
    localparam [3:0] ST_F_WR_LEAF1 = 4'd4;
    localparam [3:0] ST_F_POP_WR   = 4'd6;
    localparam [3:0] ST_L_WR_CUR   = 4'd7;
    localparam [3:0] ST_L_WR_LEAF  = 4'd8;
    localparam [3:0] ST_R_WR_CUR   = 4'd9;
    localparam [3:0] ST_R_WR_LEAF  = 4'd10;

    // Буква ветки по dbg_state (F/L/R; узел B пишется в стек sp_we, а не wr_en).
    function automatic logic [7:0] branch_ascii(input logic [3:0] st);
        case (st)
            ST_F_WR_CUR, ST_F_WR_LEAF0, ST_F_WR_LEAF1, ST_F_POP_WR: branch_ascii = 8'h46; // F
            ST_L_WR_CUR, ST_L_WR_LEAF:                              branch_ascii = 8'h4c; // L
            ST_R_WR_CUR, ST_R_WR_LEAF:                              branch_ascii = 8'h52; // R
            default:                                                branch_ascii = 8'h3f; // ?
        endcase
    endfunction

    // Распечатать одну строку узла из слова wr_data.
    task automatic print_node(input integer idx, input logic [31:0] w);
        logic [5:0]  layer;
        logic [6:0]  up, right, left;
        begin
            layer = w[29:24];
            up    = w[22:16];
            right = w[14:8];
            left  = w[6:0];
            $display("    %0d  %0d   %0d  %0d  %0d  %c",
                     idx, layer, up, left, right,
                     ((right == 7'd0) && (left == 7'd0)) ? 8'h4c : 8'h49);
        end
    endtask

    // Таблица всех узлов дерева после done.
    task automatic print_tree(input integer tag, input integer treesize);
        integer a;
        begin
            $display("  TREE[%0d] treesize=%0d:", tag, treesize);
            $display("    idx layer up  left right type");
            for (a = 0; a < treesize; a = a + 1) begin
                if (cap_seen[a]) begin
                    print_node(a, cap_mem[a]);
                end else begin
                    $display("    %0d  --   --  --  --  --  (not written)", a);
                end
            end
        end
    endtask

    initial clk = 1'b0;
    always #3.76 clk = ~clk;   // 133 МГц

    initial begin
        #2000000;
        $display("[ERROR] Testbench timeout!");
        $finish;
    end

    integer errors;

    // ------------------------------------------------------------------
    // Эталонные деревья
    // ------------------------------------------------------------------
    localparam integer NVEC = 8;
    localparam integer TOTAL_WORDS = 212;
    logic [127:0] frame_mem [0:NVEC-1];
    integer       n_mem     [0:NVEC-1];
    integer       off_mem   [0:NVEC-1];
    integer       size_mem  [0:NVEC-1];
    logic [31:0]  exp_words [0:TOTAL_WORDS-1];

    initial begin
        frame_mem[0] = 128'h00000000000000000000000050E3F00B; n_mem[0] = 12; off_mem[0] = 0; size_mem[0] = 25;
        frame_mem[1] = 128'h000000000000000000000000D438F20C; n_mem[1] = 13; off_mem[1] = 25; size_mem[1] = 27;
        frame_mem[2] = 128'h000000000000000000000000A4CCF00B; n_mem[2] = 12; off_mem[2] = 52; size_mem[2] = 25;
        frame_mem[3] = 128'h000000000000000000000000CC48F90C; n_mem[3] = 13; off_mem[3] = 77; size_mem[3] = 27;
        frame_mem[4] = 128'h0000000000000000000000008843F30B; n_mem[4] = 12; off_mem[4] = 104; size_mem[4] = 25;
        frame_mem[5] = 128'h000000000000000000000000933CF40D; n_mem[5] = 14; off_mem[5] = 129; size_mem[5] = 29;
        frame_mem[6] = 128'h000000000000000000000000423DF10C; n_mem[6] = 13; off_mem[6] = 158; size_mem[6] = 27;
        frame_mem[7] = 128'h00000000000000000000000025E3F00C; n_mem[7] = 13; off_mem[7] = 185; size_mem[7] = 27;
        exp_words[0] = 32'h03160000;
        exp_words[1] = 32'h03160000;
        exp_words[2] = 32'h03150000;
        exp_words[3] = 32'h03150000;
        exp_words[4] = 32'h03130000;
        exp_words[5] = 32'h04120000;
        exp_words[6] = 32'h04120000;
        exp_words[7] = 32'h04100000;
        exp_words[8] = 32'h050F0000;
        exp_words[9] = 32'h060E0000;
        exp_words[10] = 32'h060E0000;
        exp_words[11] = 32'h040D0000;
        exp_words[12] = 32'h040D0000;
        exp_words[13] = 32'h03110C0B;
        exp_words[14] = 32'h050F0A09;
        exp_words[15] = 32'h0410080E;
        exp_words[16] = 32'h0311070F;
        exp_words[17] = 32'h02140D10;
        exp_words[18] = 32'h03130605;
        exp_words[19] = 32'h02141204;
        exp_words[20] = 32'h01181113;
        exp_words[21] = 32'h02170302;
        exp_words[22] = 32'h02170100;
        exp_words[23] = 32'h01181516;
        exp_words[24] = 32'h00001417;
        exp_words[25] = 32'h03180000;
        exp_words[26] = 32'h03180000;
        exp_words[27] = 32'h03170000;
        exp_words[28] = 32'h04160000;
        exp_words[29] = 32'h04160000;
        exp_words[30] = 32'h03140000;
        exp_words[31] = 32'h04130000;
        exp_words[32] = 32'h04130000;
        exp_words[33] = 32'h04110000;
        exp_words[34] = 32'h05100000;
        exp_words[35] = 32'h060F0000;
        exp_words[36] = 32'h060F0000;
        exp_words[37] = 32'h040E0000;
        exp_words[38] = 32'h040E0000;
        exp_words[39] = 32'h03120D0C;
        exp_words[40] = 32'h05100B0A;
        exp_words[41] = 32'h0411090F;
        exp_words[42] = 32'h03120810;
        exp_words[43] = 32'h02150E11;
        exp_words[44] = 32'h03140706;
        exp_words[45] = 32'h02151305;
        exp_words[46] = 32'h011A1214;
        exp_words[47] = 32'h03170403;
        exp_words[48] = 32'h02191602;
        exp_words[49] = 32'h02190100;
        exp_words[50] = 32'h011A1718;
        exp_words[51] = 32'h00001519;
        exp_words[52] = 32'h03160000;
        exp_words[53] = 32'h03160000;
        exp_words[54] = 32'h03150000;
        exp_words[55] = 32'h03150000;
        exp_words[56] = 32'h03130000;
        exp_words[57] = 32'h03130000;
        exp_words[58] = 32'h04110000;
        exp_words[59] = 32'h04110000;
        exp_words[60] = 32'h04100000;
        exp_words[61] = 32'h050F0000;
        exp_words[62] = 32'h060E0000;
        exp_words[63] = 32'h070D0000;
        exp_words[64] = 32'h070D0000;
        exp_words[65] = 32'h060E0C0B;
        exp_words[66] = 32'h050F0A0D;
        exp_words[67] = 32'h04100E09;
        exp_words[68] = 32'h03120F08;
        exp_words[69] = 32'h03120706;
        exp_words[70] = 32'h02141011;
        exp_words[71] = 32'h02140504;
        exp_words[72] = 32'h01181213;
        exp_words[73] = 32'h02170302;
        exp_words[74] = 32'h02170100;
        exp_words[75] = 32'h01181516;
        exp_words[76] = 32'h00001417;
        exp_words[77] = 32'h03180000;
        exp_words[78] = 32'h04170000;
        exp_words[79] = 32'h05160000;
        exp_words[80] = 32'h06150000;
        exp_words[81] = 32'h06150000;
        exp_words[82] = 32'h03140000;
        exp_words[83] = 32'h04130000;
        exp_words[84] = 32'h04130000;
        exp_words[85] = 32'h03110000;
        exp_words[86] = 32'h03110000;
        exp_words[87] = 32'h040F0000;
        exp_words[88] = 32'h040F0000;
        exp_words[89] = 32'h040E0000;
        exp_words[90] = 32'h040E0000;
        exp_words[91] = 32'h03100D0C;
        exp_words[92] = 32'h03100B0A;
        exp_words[93] = 32'h02120E0F;
        exp_words[94] = 32'h02120908;
        exp_words[95] = 32'h011A1011;
        exp_words[96] = 32'h03140706;
        exp_words[97] = 32'h02191305;
        exp_words[98] = 32'h05160403;
        exp_words[99] = 32'h04170215;
        exp_words[100] = 32'h03180116;
        exp_words[101] = 32'h02191700;
        exp_words[102] = 32'h011A1418;
        exp_words[103] = 32'h00001219;
        exp_words[104] = 32'h03160000;
        exp_words[105] = 32'h03160000;
        exp_words[106] = 32'h04140000;
        exp_words[107] = 32'h05130000;
        exp_words[108] = 32'h05130000;
        exp_words[109] = 32'h04120000;
        exp_words[110] = 32'h04120000;
        exp_words[111] = 32'h03100000;
        exp_words[112] = 32'h040F0000;
        exp_words[113] = 32'h040F0000;
        exp_words[114] = 32'h030E0000;
        exp_words[115] = 32'h040D0000;
        exp_words[116] = 32'h040D0000;
        exp_words[117] = 32'h030E0C0B;
        exp_words[118] = 32'h02110D0A;
        exp_words[119] = 32'h03100908;
        exp_words[120] = 32'h02110F07;
        exp_words[121] = 32'h01180E10;
        exp_words[122] = 32'h03150605;
        exp_words[123] = 32'h04140403;
        exp_words[124] = 32'h03150213;
        exp_words[125] = 32'h02171214;
        exp_words[126] = 32'h02170100;
        exp_words[127] = 32'h01181516;
        exp_words[128] = 32'h00001117;
        exp_words[129] = 32'h031A0000;
        exp_words[130] = 32'h04190000;
        exp_words[131] = 32'h04190000;
        exp_words[132] = 32'h03180000;
        exp_words[133] = 32'h03180000;
        exp_words[134] = 32'h04150000;
        exp_words[135] = 32'h04150000;
        exp_words[136] = 32'h04140000;
        exp_words[137] = 32'h05130000;
        exp_words[138] = 32'h06120000;
        exp_words[139] = 32'h06120000;
        exp_words[140] = 32'h04100000;
        exp_words[141] = 32'h04100000;
        exp_words[142] = 32'h040F0000;
        exp_words[143] = 32'h040F0000;
        exp_words[144] = 32'h03110E0D;
        exp_words[145] = 32'h03110C0B;
        exp_words[146] = 32'h02170F10;
        exp_words[147] = 32'h05130A09;
        exp_words[148] = 32'h04140812;
        exp_words[149] = 32'h03161307;
        exp_words[150] = 32'h03160605;
        exp_words[151] = 32'h02171415;
        exp_words[152] = 32'h011C1116;
        exp_words[153] = 32'h021B0403;
        exp_words[154] = 32'h031A0201;
        exp_words[155] = 32'h021B0019;
        exp_words[156] = 32'h011C181A;
        exp_words[157] = 32'h0000171B;
        exp_words[158] = 32'h03180000;
        exp_words[159] = 32'h03180000;
        exp_words[160] = 32'h03170000;
        exp_words[161] = 32'h04160000;
        exp_words[162] = 32'h04160000;
        exp_words[163] = 32'h04130000;
        exp_words[164] = 32'h05120000;
        exp_words[165] = 32'h06110000;
        exp_words[166] = 32'h06110000;
        exp_words[167] = 32'h04100000;
        exp_words[168] = 32'h04100000;
        exp_words[169] = 32'h030F0000;
        exp_words[170] = 32'h040E0000;
        exp_words[171] = 32'h040E0000;
        exp_words[172] = 32'h030F0D0C;
        exp_words[173] = 32'h02150E0B;
        exp_words[174] = 32'h03140A09;
        exp_words[175] = 32'h05120807;
        exp_words[176] = 32'h04130611;
        exp_words[177] = 32'h03140512;
        exp_words[178] = 32'h02151013;
        exp_words[179] = 32'h011A0F14;
        exp_words[180] = 32'h03170403;
        exp_words[181] = 32'h02190216;
        exp_words[182] = 32'h02190100;
        exp_words[183] = 32'h011A1718;
        exp_words[184] = 32'h00001519;
        exp_words[185] = 32'h03180000;
        exp_words[186] = 32'h03180000;
        exp_words[187] = 32'h03170000;
        exp_words[188] = 32'h03170000;
        exp_words[189] = 32'h03150000;
        exp_words[190] = 32'h04140000;
        exp_words[191] = 32'h04140000;
        exp_words[192] = 32'h04120000;
        exp_words[193] = 32'h04120000;
        exp_words[194] = 32'h04110000;
        exp_words[195] = 32'h05100000;
        exp_words[196] = 32'h060F0000;
        exp_words[197] = 32'h070E0000;
        exp_words[198] = 32'h070E0000;
        exp_words[199] = 32'h060F0D0C;
        exp_words[200] = 32'h05100B0E;
        exp_words[201] = 32'h04110A0F;
        exp_words[202] = 32'h03131009;
        exp_words[203] = 32'h03130807;
        exp_words[204] = 32'h02161112;
        exp_words[205] = 32'h03150605;
        exp_words[206] = 32'h02161404;
        exp_words[207] = 32'h011A1315;
        exp_words[208] = 32'h02190302;
        exp_words[209] = 32'h02190100;
        exp_words[210] = 32'h011A1718;
        exp_words[211] = 32'h00001619;
    end

    // ------------------------------------------------------------------
    // Модель источника кодов (аналог читающей стороны tcode)
    // ------------------------------------------------------------------
    logic         src_active;
    logic [127:0] src_frame;
    integer       src_n;
    integer       src_k;
    integer       src_gap;
    integer       pause_between;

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
            src_active <= 1'b0;
            tlen_r     <= 8'd0;
            tavail_r   <= 1'b0;
            code_r     <= 2'b00;
            src_k      <= 0;
            src_gap    <= 0;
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
                        tavail_r <= 1'b0;
                        src_gap  <= pause_between;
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
    // Перехват записей hufftbl
    // ------------------------------------------------------------------
    logic [31:0] cap_mem  [0:255];
    logic        cap_seen [0:255];
    integer      cap_cnt;
    logic        cap_dup;
    logic        capture_en;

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

    // done должен быть импульсом 1 такт; rd только при tavail=1.
    logic done_d;
    always @(posedge clk) begin
        if (rst) begin
            done_d <= 1'b0;
        end else begin
            if (done && done_d) begin
                $display("  ERROR: done длительностью > 1 такта");
                errors = errors + 1;
            end
            if (rd && !tavail) begin
                $display("  ERROR: rd=1 при tavail=0");
                errors = errors + 1;
            end
            done_d <= done;
        end
    end

    // ------------------------------------------------------------------
    // Пошаговый треис записей узлов (при каждом импульсе wr_en).
    // ------------------------------------------------------------------
    always @(posedge clk) begin
        if (!rst && wr_en) begin
            $display("  TRACE wr_en=%c cur=%0d layer=%0d lch=%0d rch=%0d alloc=%0d leafc=%0d",
                     branch_ascii(dbg_state),
                     dbg_cur, dbg_layer, dbg_lch, dbg_rch, dbg_alloc, dbg_leafc);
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

    task automatic src_start(input [127:0] f, input integer n,
                             input integer pre_delay, input integer gap);
        begin
            @(posedge clk); #1;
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

    task automatic check_vector(input integer v, input integer lat);
        integer a, exp_total;
        begin
            exp_total = (2 * n_mem[v]) + 1;
            if (cap_dup) begin
                $display("  ERROR[%0d]: повтор/адрес за пределами дерева", v);
                errors = errors + 1;
            end
            if (cap_cnt !== exp_total) begin
                $display("  ERROR[%0d]: записей %0d, ожидалось %0d",
                         v, cap_cnt, exp_total);
                errors = errors + 1;
            end
            for (a = 0; a < exp_total; a = a + 1) begin
                if (!cap_seen[a]) begin
                    $display("  ERROR[%0d]: узел %0d не записан", v, a);
                    errors = errors + 1;
                end else if (cap_mem[a] !== exp_words[off_mem[v] + a]) begin
                    $display("  ERROR[%0d]: узел %0d = %08h, ожидалось %08h",
                             v, a, cap_mem[a], exp_words[off_mem[v] + a]);
                    errors = errors + 1;
                end
            end
            if (error !== 1'b0) begin
                $display("  ERROR[%0d]: error=1 на валидном дереве", v);
                errors = errors + 1;
            end
            if (busy !== 1'b0) begin
                $display("  ERROR[%0d]: busy=1 после done", v);
                errors = errors + 1;
            end
            $display("  TCode #%0d: N=%0d, узлов=%0d, latency=%0d OK",
                     v, n_mem[v], exp_total, lat);
        end
    endtask

    task automatic run_vector(input integer v, output integer lat);
        integer c, maxc, a;
        begin
            clear_capture();
            capture_en = 1'b1;
            src_start(frame_mem[v], n_mem[v], 0, 0);
            lat = 0;
            maxc = 4000;
            c = 0;
            while ((done !== 1'b1) && (error !== 1'b1) && (c < maxc)) begin
                @(posedge clk);
                c = c + 1;
            end
            lat = c;
            // done — импульс 1 такт: проверяем сразу, до #1 (иначе сменится на 0).
            if (error === 1'b1) begin
                // Частичный дамп заполненных узлов при ошибке / DRAIN.
                $display("  ERROR[%0d]: error=1, done=%0d, treesize(ожидалось)=%0d",
                         v, done, (2 * n_mem[v]) + 1);
                $display("  PARTIAL TREE[%0d] cap_cnt=%0d:", v, cap_cnt);
                $display("    idx layer up  left right type");
                for (a = 0; (a < cap_cnt) && (a < 256); a = a + 1) begin
                    if (cap_seen[a]) begin
                        print_node(a, cap_mem[a]);
                    end
                end
            end else if (done === 1'b1) begin
                print_tree(v, (2 * n_mem[v]) + 1);
            end
            #1;
            if (!done) begin
                @(posedge clk); #1;
            end
            check_vector(v, lat);
            @(posedge clk); #1;
        end
    endtask

    integer v, lat;
    initial begin
        errors = 0;
        rst = 1'b1;
        tlen_r = 8'd0;
        tavail_r = 1'b0;
        code_r = 2'b00;
        src_active = 1'b0;
        src_gap = 0;
        pause_between = 0;
        capture_en = 1'b0;
        done_d = 1'b0;
        repeat (5) @(negedge clk);
        rst = 1'b0;
        repeat (10) @(posedge clk); #1;

        for (v = 0; v < NVEC; v = v + 1) begin
            run_vector(v, lat);
        end

        repeat (10) @(posedge clk);
        if (errors == 0) begin
            $display("TEST PASSED");
        end else begin
            $display("TEST FAILED: errors=%0d", errors);
            $fatal(1, "autoenum group test failed");
        end
        $finish;
    end

    initial begin
        $dumpfile("build/autoenum_qwen9b_4096_tb.vcd");
        $dumpvars(0, autoenum_qwen9b_4096_tb);
    end

endmodule
