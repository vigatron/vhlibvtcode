// ===========================================================================
// tcode — приём TCode-строма и потоковая выдача 2-битных кодов типов.
//
// Стандарт: Verilog-2005 (IEEE 1364-2005).
//
// Роль модуля:
//   * приём кадров TCode по потоковому интерфейсу rx_start/rx_en/rx_data;
//   * буферизация кадров в tcodebuff (2 слота x 16 байт, ping-pong);
//   * потоковая выдача очередного 2-битного кода типа (F/L/R/B) по rd
//     с латентностью 1 такт; tavail — есть невычитанный валидный код.
//
// Протокол приёма:
//   rx_start=1 && rx_en=1 — заголовок rx_data=N-1, N=rx_data+1;
//   rx_start=0 && rx_en=1 — байт данных (4 кода) в слот slot_wr;
//   rx_en=0               — NOP/пауза;
//   кадр завершён после D=ceil(N/4) байт данных, затем slot_wr
//   переключается (ping-pong). Заголовок в tcodebuff не пишется.
//
// Протокол чтения:
//   tavail=1, если rd_ptr < N и байт rd_ptr>>2 уже принят в слот slot_rd;
//   rd=1 && tavail=1 в такте T -> obus в T+1, rd_ptr++;
//   rd=1 && tavail=0 игнорируется;
//   при rd_ptr == N слот освобождается, slot_rd переключается.
//
// Ошибки (error сбрасывается на валидном старте следующего кадра или rst):
//   E1 — N > 60 (rx_data > 59), кадр не стартует, частичный кадр отбрасывается;
//   E2 — байт данных без активного заголовка (включая лишний байт после D);
//   E3 — rx_start до завершения пакета: старый кадр отбрасывается, новый стартует;
//   E4 — новый кадр при занятых обоих слотах;
//   E5 — rx_start=1 при rx_en=0, старт игнорируется.
// ===========================================================================
module tcode #(
    parameter TC_MAXBYTES = 16,   // кадр <= 16 байт (заголовок N-1 + данные)
    parameter TBUFF_BYTES = 32    // tcodebuff = 2 слота x 16 байт
)(
    input  wire        clk,
    input  wire        rst,

    // --- приём TCode ---
    input  wire        rx_start,    // 1 — заголовок N-1, 0 — байт данных
    input  wire        rx_en,       // 1 — rx_data валиден, 0 — NOP/пауза
    input  wire [7:0]  rx_data,

    // --- чтение: 2-битные коды типов ---
    input  wire        rd,
    output wire [1:0]  obus,
    output wire        tavail,
    output wire [7:0]  tlen,

    // --- статус ---
    output wire        busy,
    output wire        error
);

    // Максимальное число 2-битных кодов: 4*(16-1) = 60.
    localparam [7:0] MAX_N = (TC_MAXBYTES - 1) * 4;

    // Данные: 2 слота по 16 байт, заголовок не хранится.
    reg  [7:0]  tcodebuff [0:TBUFF_BYTES-1];

    // Метаданные слотов.
    reg  [7:0]  slot_n      [0:1];   // N — число 2-битных кодов в слоте
    reg  [4:0]  slot_nbytes [0:1];   // число уже принятых байт данных
    reg         slot_active [0:1];   // слот занят кадром

    reg         slot_wr;             // слот приёма
    reg         slot_rd;             // слот чтения
    reg         wr_active;           // принят заголовок, ждём байты данных
    reg  [4:0]  wr_ptr;              // число принятых байт текущего кадра
    reg  [6:0]  rd_ptr;              // число вычитанных кодов (0..N)
    reg  [1:0]  obus_q;
    reg         err_q;

    integer k;

    // ------------------------------------------------------------------
    // События приёма и вычисление D = ceil(N/4)
    // ------------------------------------------------------------------
    wire       rx_start_en = rx_start & rx_en;
    wire       rx_hdr_e1   = rx_start_en & (rx_data > (MAX_N - 8'd1));
    wire [7:0] hdr_n       = rx_data + 8'd1;

    wire [8:0] wr_n_round   = {1'b0, slot_n[slot_wr]} + 9'd3;
    wire [4:0] wr_d_bytes   = wr_n_round[6:2];
    wire [5:0] wr_cnt_next  = {1'b0, wr_ptr} + 6'd1;
    wire       wr_last_byte = (wr_cnt_next >= {1'b0, wr_d_bytes});

    // ------------------------------------------------------------------
    // Чтение: выбор байта и 2-битного поля (MSB-first внутри байта)
    // ------------------------------------------------------------------
    wire [3:0] rd_byte_idx = rd_ptr[5:2];
    wire [2:0] rd_sh       = (3'd3 - {1'b0, rd_ptr[1:0]}) << 1; // 6,4,2,0
    wire [7:0] rd_byte     = tcodebuff[{slot_rd, rd_byte_idx}];
    wire [1:0] rd_code     = (rd_byte >> rd_sh) & 2'b11;

    wire       rd_in_range   = ({1'b0, rd_ptr} < slot_n[slot_rd]);
    wire       rd_byte_avail = ({1'b0, rd_byte_idx} < slot_nbytes[slot_rd]);
    wire       rd_ok         = slot_active[slot_rd] & rd_in_range & rd_byte_avail;
    wire       rd_fire       = rd & rd_ok;
    wire [7:0] rd_ptr_next   = {1'b0, rd_ptr} + 8'd1;
    wire       rd_last       = (rd_ptr_next >= slot_n[slot_rd]);

    // ------------------------------------------------------------------
    // Основной процесс: чтение, приём, ошибки, ping-pong
    // ------------------------------------------------------------------
    always @(posedge clk) begin
        if (rst) begin
            slot_wr        <= 1'b0;
            slot_rd        <= 1'b0;
            wr_active      <= 1'b0;
            wr_ptr         <= 5'd0;
            rd_ptr         <= 7'd0;
            obus_q         <= 2'b00;
            err_q          <= 1'b0;
            slot_active[0] <= 1'b0;
            slot_active[1] <= 1'b0;
            slot_n[0]      <= 8'd0;
            slot_n[1]      <= 8'd0;
            slot_nbytes[0] <= 5'd0;
            slot_nbytes[1] <= 5'd0;
            for (k = 0; k < TBUFF_BYTES; k = k + 1) begin
                tcodebuff[k] <= 8'h00;
            end
        end else begin
            // ---------------- потоковое чтение ----------------
            if (rd_fire) begin
                obus_q <= rd_code;
                if (rd_last) begin
                    // кадр прочитан: освободить слот и переключить slot_rd
                    slot_active[slot_rd] <= 1'b0;
                    slot_n[slot_rd]      <= 8'd0;
                    slot_nbytes[slot_rd] <= 5'd0;
                    slot_rd              <= ~slot_rd;
                    rd_ptr               <= 7'd0;
                end else begin
                    rd_ptr <= rd_ptr + 7'd1;
                end
            end

            // ---------------- приём кадра ----------------
            if (rx_start && !rx_en) begin
                // E5: старт без валидного rx_en — игнорировать
                err_q <= 1'b1;
            end else if (rx_start_en) begin
                if (rx_hdr_e1) begin
                    // E1: N > MAX_N — заголовок отклонён
                    err_q <= 1'b1;
                    if (wr_active) begin
                        // частичный кадр отбрасывается
                        wr_active            <= 1'b0;
                        wr_ptr               <= 5'd0;
                        slot_active[slot_wr] <= 1'b0;
                        slot_n[slot_wr]      <= 8'd0;
                        slot_nbytes[slot_wr] <= 5'd0;
                        if (slot_rd == slot_wr) begin
                            rd_ptr <= 7'd0;
                            if (slot_active[~slot_wr]) begin
                                slot_rd <= ~slot_wr;
                            end
                        end
                    end
                end else if (wr_active) begin
                    // E3: повторный старт до завершения пакета:
                    // старый кадр отбрасывается, новый стартует в том же слоте
                    err_q                <= 1'b1;
                    slot_active[slot_wr] <= 1'b1;
                    slot_n[slot_wr]      <= hdr_n;
                    slot_nbytes[slot_wr] <= 5'd0;
                    wr_ptr               <= 5'd0;
                    if (slot_rd == slot_wr) begin
                        rd_ptr <= 7'd0;
                    end
                end else if (slot_active[slot_wr]) begin
                    // E4: оба слота заняты, принять кадр некуда
                    err_q <= 1'b1;
                end else begin
                    // валидный заголовок нового кадра
                    err_q                <= 1'b0;
                    slot_active[slot_wr] <= 1'b1;
                    slot_n[slot_wr]      <= hdr_n;
                    slot_nbytes[slot_wr] <= 5'd0;
                    wr_ptr               <= 5'd0;
                    wr_active            <= 1'b1;
                end
            end else if (rx_en) begin
                // байт данных (rx_start=0, rx_en=1)
                if (wr_active) begin
                    tcodebuff[{slot_wr, wr_ptr[3:0]}] <= rx_data;
                    wr_ptr               <= wr_ptr + 5'd1;
                    slot_nbytes[slot_wr] <= wr_ptr + 5'd1;
                    if (wr_last_byte) begin
                        wr_active <= 1'b0;
                        wr_ptr    <= 5'd0;
                        slot_wr   <= ~slot_wr;
                    end
                end else begin
                    // E2: байт данных без активного заголовка
                    // (сирота или лишний байт после D)
                    err_q <= 1'b1;
                end
            end
        end
    end

    // ------------------------------------------------------------------
    // Выходы
    // ------------------------------------------------------------------
    assign obus   = obus_q;
    assign tavail = rd_ok;
    assign tlen   = slot_active[slot_rd] ? slot_n[slot_rd] : 8'd0;
    assign busy   = wr_active | slot_active[0] | slot_active[1];
    assign error  = err_q;

endmodule
