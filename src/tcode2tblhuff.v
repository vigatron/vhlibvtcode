// ===========================================================================
// tcode2tblhuff — TOP DUT (имя файла историческое; промежуточная стадия).
//
// Назначение — TOP DUT для восстановления Huffman Tree по потоку TCode.
// TOP DUT объединяет: tcode, autoenum, hufftbl, SPORT_RAM_2K, DPORT_RAM_2K.
//   rx_start/rx_en/rx_data ──> [ tcode ] ──rd/obus/tavail──> [ autoenum ]
//   ──> [ hufftbl ] ──(левый порт)──> DPORT_RAM_2K
//                                        (правый порт) ──> TOP
//
// СЕЙЧАС РЕАЛИЗОВАН ТОЛЬКО `tcode` (этап M1). Пока нет autoenum/hufftbl/RAM,
// модуль выведен как обёртка над `tcode`: наружу отдаются 2-битные коды
// типов и статус приёма. Порты TOP DUT будут переработаны на этапе M2.
//
// Стандарт: Verilog-2005 (IEEE 1364-2005).
// ===========================================================================
module tcode2tblhuff #(
    parameter TC_MAXBYTES = 16,            // кадр TCode <= 16 байт
    parameter TBUFF_BYTES = 32             // tcodebuff: 2 слота x 16 байт
)(
    input  wire        clk,
    input  wire        rst_n,

    // --- входной стрим TCode ---
    input  wire        rx_start,           // 1 — заголовок N-1, 0 — данные
    input  wire        rx_en,              // 1 — rx_data валиден, 0 — пауза
    input  wire [7:0]  rx_data,

    // --- выход `tcode`: 2-битные коды типов ---
    input  wire        rd,                 // запрос следующего кода
    output wire [1:0]  obus,               // код типа F/L/R/B
    output wire        tavail,             // есть невычитанный валидный код
    output wire [7:0]  tlen,               // N = число 2-битных кодов

    // --- статус ---
    output wire        busy,
    output wire        error
);

    tcode #(
        .TC_MAXBYTES (TC_MAXBYTES),
        .TBUFF_BYTES (TBUFF_BYTES)
    ) u_tcode (
        .clk      (clk),
        .rst      (~rst_n),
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

    // TODO(M2): подключить autoenum, hufftbl и оба RAM.
    // TODO(docs): точный интерфейс доступа TOP к правому порту DPORT_RAM_2K — позже.

endmodule
