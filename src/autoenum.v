// ===========================================================================
// autoenum — восстановление Huffman Tree по потоку 2-битных кодов TCode.
//
// Стандарт: Verilog-2005 (IEEE 1364-2005).
//
// Роль:
//   * принимает от tcode 2-битные типы узлов F/L/R/B через rd/tavail/code
//     (латентность rd -> code 1 такт, префитч следующего кода);
//   * итеративный DFS со стеком: стек B-узлов хранится в SPORT_RAM_2K
//     (512 x 32 бита), одна запись — 32-битное слово
//       {2'b00, layer[5:0], 1'b0, up[6:0], 1'b0, p_idx[6:0], 1'b0, left[6:0]};
//   * готовые узлы пишет через wr_en/wr_addr/wr_data в hufftbl
//     ({layer, up, right, left}); каждый узел 1 раз, всего 2N+1 записей;
//   * при ошибке последовательности добирает оставшиеся N - req_cnt кодов
//     (DRAIN) и выставляет error=1, busy=0, done=0.
//
// Протокол чтения кодов:
//   rd=1 && tavail=1 в такте T -> code валиден в T+1; запросы не делаются
//   при req_cnt == N. Префитч следующего кода совмещается с последним
//   тактом ветки (L/R/B и pop узла F).
//
// done — импульс 1 такт после завершения построения и финальных проверок;
// дополнительный такт FINAL учитывает задержку регистра wr_* в hufftbl.
// ===========================================================================
module autoenum #(
    parameter IDX_W   = 7,   // индексы узлов 0..120
    parameter LAYER_W = 6    // глубина 0..60
)(
    input  wire              clk,
    input  wire              rst,

    // от tcode
    input  wire [7:0]        tlen,      // N = число 2-битных кодов (1..60)
    input  wire              tavail,    // есть невычитанный валидный код
    input  wire [1:0]        code,      // 00 F, 01 L, 10 R, 11 B
    output wire              rd,

    // в hufftbl (запись узлов)
    output wire              wr_en,
    output wire [8:0]        wr_addr,
    output wire [31:0]       wr_data,

    // в SPORT_RAM_2K (стек 512 x 32)
    output wire              sp_we,
    output wire [8:0]        sp_addr,
    output wire [31:0]       sp_wdata,
    input  wire [31:0]       sp_rdata,

    // статус
    output wire              busy,
    output wire              done,
    output wire              error
);

    // ------------------------------------------------------------------
    // FSM
    // ------------------------------------------------------------------
    localparam [3:0] S_IDLE       = 4'd0;
    localparam [3:0] S_GET        = 4'd1;
    localparam [3:0] S_F_WR_CUR   = 4'd2;
    localparam [3:0] S_F_WR_LEAF0 = 4'd3;
    localparam [3:0] S_F_WR_LEAF1 = 4'd4;
    localparam [3:0] S_F_POP_RD   = 4'd5;
    localparam [3:0] S_F_POP_WR   = 4'd6;
    localparam [3:0] S_L_WR_CUR   = 4'd7;
    localparam [3:0] S_L_WR_LEAF  = 4'd8;
    localparam [3:0] S_R_WR_CUR   = 4'd9;
    localparam [3:0] S_R_WR_LEAF  = 4'd10;
    localparam [3:0] S_B_PUSH     = 4'd11;
    localparam [3:0] S_FINAL      = 4'd12;
    localparam [3:0] S_DONE       = 4'd13;
    localparam [3:0] S_DRAIN      = 4'd14;
    localparam [3:0] S_ERR        = 4'd15;

    reg [3:0]           state;

    reg [7:0]           n;          // N (1..60)
    reg [IDX_W-1:0]     rootidx;    // 2N
    reg [IDX_W-1:0]     sizesyms;   // N+1
    reg [IDX_W-1:0]     alloc;      // следующий внутренний узел (вниз от 2N-1)
    reg [IDX_W-1:0]     leafc;      // следующий лист (0..N+1)
    reg [IDX_W-1:0]     cur;        // текущий внутренний узел
    reg [LAYER_W-1:0]   layer;      // глубина cur
    reg [IDX_W-1:0]     up;         // родитель cur (у корня 0)

    reg [IDX_W-1:0]     lch;        // левый ребёнок текущей ветки
    reg [IDX_W-1:0]     rch;        // правый ребёнок текущей ветки

    reg [9:0]           sp;         // число записей стека (0..512)
    reg [7:0]           req_cnt;    // число запрошенных кодов (0..N)
    reg [7:0]           use_cnt;    // число использованных кодов (0..N)
    reg                 code_rdy;   // code валиден в текущем такте (после rd)
    reg                 err_q;

    // ------------------------------------------------------------------
    // Вспомогательные комбинационные величины
    // ------------------------------------------------------------------
    wire [7:0] leafc_plus2 = {1'b0, leafc} + 8'd2;
    wire       f_leaf_ok   = (leafc_plus2 <= {1'b0, sizesyms});
    wire       leaf_ok     = (leafc < sizesyms);
    wire       alloc_ok    = (alloc > n[IDX_W-1:0]);
    wire       stack_ok    = (sp < 10'd512);

    wire [LAYER_W-1:0] layer_inc = layer + {{(LAYER_W-1){1'b0}}, 1'b1};

    // Запросы кодов:
    //   get_fetch  — в S_GET, когда код ещё не получен;
    //   early_fetch — префитч в последнем такте ветки (перед S_GET);
    //   drain_fetch — дренаж оставшихся кодов при ошибке.
    wire early_state = (state == S_L_WR_LEAF) || (state == S_R_WR_LEAF) ||
                       (state == S_B_PUSH)    || (state == S_F_POP_WR);

    wire get_fetch   = (state == S_GET) && !code_rdy &&
                       (req_cnt < n) && tavail;
    wire early_fetch = early_state && !code_rdy &&
                       (use_cnt < n) && (req_cnt < n) && tavail;
    wire drain_fetch = (state == S_DRAIN) && (req_cnt < n) && tavail;

    assign rd = get_fetch | early_fetch | drain_fetch;
    wire rd_fire = rd;  // rd уже сформирован только при tavail=1

    // ------------------------------------------------------------------
    // Выходные сигналы hufftbl и SPORT_RAM_2K (комбинационные от state)
    // ------------------------------------------------------------------
    reg        wr_en_r;
    reg [8:0]  wr_addr_r;
    reg [31:0] wr_data_r;
    reg        sp_we_r;
    reg [8:0]  sp_addr_r;
    reg [31:0] sp_wdata_r;

    // Поля, извлекаемые из стека при pop (валидны в S_F_POP_WR).
    wire [IDX_W-1:0]   st_pidx  = sp_rdata[8 +: IDX_W];
    wire [IDX_W-1:0]   st_left  = sp_rdata[0 +: IDX_W];
    wire [IDX_W-1:0]   st_up    = sp_rdata[16 +: IDX_W];
    wire [LAYER_W-1:0] st_layer = sp_rdata[24 +: LAYER_W];

    always @(*) begin
        wr_en_r   = 1'b0;
        wr_addr_r = 9'd0;
        wr_data_r = 32'd0;
        sp_we_r   = 1'b0;
        sp_addr_r = 9'd0;
        sp_wdata_r = 32'd0;

        case (state)
            S_F_WR_CUR: begin
                wr_en_r   = 1'b1;
                wr_addr_r = {2'b00, cur};
                wr_data_r = {2'b00, layer, 1'b0, up, 1'b0, rch, 1'b0, lch};
            end
            S_F_WR_LEAF0: begin
                wr_en_r   = 1'b1;
                wr_addr_r = {2'b00, lch};
                wr_data_r = {2'b00, layer_inc, 1'b0, cur, 16'd0};
            end
            S_F_WR_LEAF1: begin
                wr_en_r   = 1'b1;
                wr_addr_r = {2'b00, rch};
                wr_data_r = {2'b00, layer_inc, 1'b0, cur, 16'd0};
            end
            S_F_POP_RD: begin
                // Синхронное чтение SPORT_RAM_2K: адрес (sp-1).
                sp_addr_r = sp[8:0] - 9'd1;
            end
            S_F_POP_WR: begin
                // Пишем завершённый B-узел: right = alloc (до декремента).
                wr_en_r   = 1'b1;
                wr_addr_r = {2'b00, st_pidx};
                wr_data_r = {2'b00, st_layer, 1'b0, st_up,
                             1'b0, alloc, 1'b0, st_left};
            end
            S_L_WR_CUR: begin
                wr_en_r   = 1'b1;
                wr_addr_r = {2'b00, cur};
                wr_data_r = {2'b00, layer, 1'b0, up, 1'b0, rch, 1'b0, lch};
            end
            S_L_WR_LEAF: begin
                wr_en_r   = 1'b1;
                wr_addr_r = {2'b00, rch};
                wr_data_r = {2'b00, layer_inc, 1'b0, cur, 16'd0};
            end
            S_R_WR_CUR: begin
                wr_en_r   = 1'b1;
                wr_addr_r = {2'b00, cur};
                wr_data_r = {2'b00, layer, 1'b0, up, 1'b0, rch, 1'b0, lch};
            end
            S_R_WR_LEAF: begin
                wr_en_r   = 1'b1;
                wr_addr_r = {2'b00, lch};
                wr_data_r = {2'b00, layer_inc, 1'b0, cur, 16'd0};
            end
            S_B_PUSH: begin
                sp_we_r    = 1'b1;
                sp_addr_r  = sp[8:0];
                // p_idx временно хранится в поле right.
                sp_wdata_r = {2'b00, layer, 1'b0, up, 1'b0, cur, 1'b0, lch};
            end
            default: begin
                wr_en_r = 1'b0;
                sp_we_r = 1'b0;
            end
        endcase
    end

    assign wr_en    = wr_en_r;
    assign wr_addr  = wr_addr_r;
    assign wr_data  = wr_data_r;
    assign sp_we    = sp_we_r;
    assign sp_addr  = sp_addr_r;
    assign sp_wdata = sp_wdata_r;

    assign busy  = (state != S_IDLE) && (state != S_DONE) && (state != S_ERR);
    assign done  = (state == S_DONE);
    assign error = err_q;

    // ------------------------------------------------------------------
    // Основной процесс
    // ------------------------------------------------------------------
    always @(posedge clk) begin
        if (rst) begin
            state    <= S_IDLE;
            n        <= 8'd0;
            rootidx  <= {IDX_W{1'b0}};
            sizesyms <= {IDX_W{1'b0}};
            alloc    <= {IDX_W{1'b0}};
            leafc    <= {IDX_W{1'b0}};
            cur      <= {IDX_W{1'b0}};
            layer    <= {LAYER_W{1'b0}};
            up       <= {IDX_W{1'b0}};
            lch      <= {IDX_W{1'b0}};
            rch      <= {IDX_W{1'b0}};
            sp       <= 10'd0;
            req_cnt  <= 8'd0;
            use_cnt  <= 8'd0;
            code_rdy <= 1'b0;
            err_q    <= 1'b0;
        end else begin
            // Учёт каждого успешного запроса кода.
            if (rd_fire) begin
                req_cnt <= req_cnt + 8'd1;
                if ((state == S_GET) || early_state) begin
                    code_rdy <= 1'b1;
                end
            end

            case (state)
                // ------------------------------------------------------
                S_IDLE: begin
                    if (tavail) begin
                        if ((tlen == 8'd0) || (tlen > 8'd60)) begin
                            // Защитная проверка диапазона N.
                            err_q <= 1'b1;
                        end else begin
                            n        <= tlen;
                            rootidx  <= {tlen[5:0], 1'b0};
                            sizesyms <= {1'b0, tlen[5:0]} + 7'd1;
                            alloc    <= {tlen[5:0], 1'b0} - 7'd1;
                            leafc    <= {IDX_W{1'b0}};
                            cur      <= {tlen[5:0], 1'b0};
                            layer    <= {LAYER_W{1'b0}};
                            up       <= {IDX_W{1'b0}};
                            lch      <= {IDX_W{1'b0}};
                            rch      <= {IDX_W{1'b0}};
                            sp       <= 10'd0;
                            req_cnt  <= 8'd0;
                            use_cnt  <= 8'd0;
                            code_rdy <= 1'b0;
                            err_q    <= 1'b0;
                            state    <= S_GET;
                        end
                    end
                end

                // ------------------------------------------------------
                S_GET: begin
                    if (code_rdy) begin
                        code_rdy <= 1'b0;
                        use_cnt  <= use_cnt + 8'd1;
                        case (code)
                            2'b00: begin // F
                                if (!f_leaf_ok) begin
                                    state <= S_DRAIN;
                                end else begin
                                    lch   <= leafc;
                                    rch   <= leafc + 7'd1;
                                    leafc <= leafc + 7'd2;
                                    state <= S_F_WR_CUR;
                                end
                            end
                            2'b01: begin // L
                                if (!alloc_ok || !leaf_ok) begin
                                    state <= S_DRAIN;
                                end else begin
                                    lch   <= alloc;
                                    rch   <= leafc;
                                    alloc <= alloc - 7'd1;
                                    leafc <= leafc + 7'd1;
                                    state <= S_L_WR_CUR;
                                end
                            end
                            2'b10: begin // R
                                if (!alloc_ok || !leaf_ok) begin
                                    state <= S_DRAIN;
                                end else begin
                                    lch   <= leafc;
                                    rch   <= alloc;
                                    alloc <= alloc - 7'd1;
                                    leafc <= leafc + 7'd1;
                                    state <= S_R_WR_CUR;
                                end
                            end
                            2'b11: begin // B
                                if (!alloc_ok || !stack_ok) begin
                                    state <= S_DRAIN;
                                end else begin
                                    lch   <= alloc;
                                    alloc <= alloc - 7'd1;
                                    state <= S_B_PUSH;
                                end
                            end
                        endcase
                    end else if (req_cnt >= n) begin
                        // Кодов больше нет, а работа не завершена.
                        state <= S_DRAIN;
                    end
                end

                // ------------------------------------------------------
                S_F_WR_CUR: begin
                    state <= S_F_WR_LEAF0;
                end
                S_F_WR_LEAF0: begin
                    state <= S_F_WR_LEAF1;
                end
                S_F_WR_LEAF1: begin
                    if (sp == 10'd0) begin
                        state <= S_FINAL;
                    end else if (!alloc_ok) begin
                        state <= S_DRAIN;
                    end else begin
                        state <= S_F_POP_RD;
                    end
                end
                S_F_POP_RD: begin
                    state <= S_F_POP_WR;
                end
                S_F_POP_WR: begin
                    // Завершён B-узел: right=alloc, затем спуск в right.
                    cur   <= alloc;
                    up    <= st_pidx;
                    layer <= st_layer + 6'd1;
                    alloc <= alloc - 7'd1;
                    sp    <= sp - 10'd1;
                    state <= S_GET;
                end

                // ------------------------------------------------------
                S_L_WR_CUR: begin
                    state <= S_L_WR_LEAF;
                end
                S_L_WR_LEAF: begin
                    cur   <= lch;
                    up    <= cur;
                    layer <= layer_inc;
                    state <= S_GET;
                end

                // ------------------------------------------------------
                S_R_WR_CUR: begin
                    state <= S_R_WR_LEAF;
                end
                S_R_WR_LEAF: begin
                    cur   <= rch;
                    up    <= cur;
                    layer <= layer_inc;
                    state <= S_GET;
                end

                // ------------------------------------------------------
                S_B_PUSH: begin
                    sp    <= sp + 10'd1;
                    cur   <= lch;
                    up    <= cur;
                    layer <= layer_inc;
                    state <= S_GET;
                end

                // ------------------------------------------------------
                S_FINAL: begin
                    if ((leafc == sizesyms) && (alloc == n[IDX_W-1:0]) &&
                        (use_cnt == n) && (req_cnt == n) && (sp == 10'd0)) begin
                        state <= S_DONE;
                    end else begin
                        state <= S_DRAIN;
                    end
                end

                S_DONE: begin
                    state <= S_IDLE;
                end

                // ------------------------------------------------------
                S_DRAIN: begin
                    if ((req_cnt >= n) ||
                        (rd_fire && ((req_cnt + 8'd1) >= n))) begin
                        err_q <= 1'b1;
                        state <= S_ERR;
                    end
                end

                S_ERR: begin
                    state <= S_IDLE;
                end

                default: begin
                    state <= S_IDLE;
                end
            endcase
        end
    end

endmodule
