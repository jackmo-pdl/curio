import Foundation

// MARK: - Pure Swift 6 ISO/IEC 16022 DataMatrix (ECC 200) 2D Matrix Encoder

public enum BarcodeDataMatrixEncoder {

    private struct SymbolInfo: Sendable {
        let isRectangular: Bool
        let dataCapacity: Int
        let errorCodewordsPerBlock: Int
        let matrixWidth: Int   // Single data region inner width (excluding finder/clock edges)
        let matrixHeight: Int  // Single data region inner height (excluding finder/clock edges)
        let horizontalRegions: Int
        let verticalRegions: Int
        let rsBlockCount: Int

        var mappingCols: Int { matrixWidth * horizontalRegions }
        var mappingRows: Int { matrixHeight * verticalRegions }
        var symbolWidth: Int { mappingCols + horizontalRegions * 2 }
        var symbolHeight: Int { mappingRows + verticalRegions * 2 }

        func dataLengthForInterleavedBlock(_ block: Int) -> Int {
            // ISO 16022 Table 7: 144x144 (dataCapacity=1558, 10 blocks) has 156 bytes in blocks 0..7 and 155 in blocks 8..9
            if dataCapacity == 1558 && rsBlockCount == 10 {
                return block <= 7 ? 156 : 155
            }
            return dataCapacity / rsBlockCount
        }
    }

    // Complete 30-symbol ISO/IEC 16022 ECC 200 table (24 square + 6 rectangular) ordered by data capacity
    private static let symbols: [SymbolInfo] = [
        SymbolInfo(isRectangular: false, dataCapacity: 3, errorCodewordsPerBlock: 5, matrixWidth: 8, matrixHeight: 8, horizontalRegions: 1, verticalRegions: 1, rsBlockCount: 1),
        SymbolInfo(isRectangular: false, dataCapacity: 5, errorCodewordsPerBlock: 7, matrixWidth: 10, matrixHeight: 10, horizontalRegions: 1, verticalRegions: 1, rsBlockCount: 1),
        SymbolInfo(isRectangular: true, dataCapacity: 5, errorCodewordsPerBlock: 7, matrixWidth: 16, matrixHeight: 6, horizontalRegions: 1, verticalRegions: 1, rsBlockCount: 1),
        SymbolInfo(isRectangular: false, dataCapacity: 8, errorCodewordsPerBlock: 10, matrixWidth: 12, matrixHeight: 12, horizontalRegions: 1, verticalRegions: 1, rsBlockCount: 1),
        SymbolInfo(isRectangular: true, dataCapacity: 10, errorCodewordsPerBlock: 11, matrixWidth: 14, matrixHeight: 6, horizontalRegions: 2, verticalRegions: 1, rsBlockCount: 1),
        SymbolInfo(isRectangular: false, dataCapacity: 12, errorCodewordsPerBlock: 12, matrixWidth: 14, matrixHeight: 14, horizontalRegions: 1, verticalRegions: 1, rsBlockCount: 1),
        SymbolInfo(isRectangular: true, dataCapacity: 16, errorCodewordsPerBlock: 14, matrixWidth: 24, matrixHeight: 10, horizontalRegions: 1, verticalRegions: 1, rsBlockCount: 1),
        SymbolInfo(isRectangular: false, dataCapacity: 18, errorCodewordsPerBlock: 14, matrixWidth: 16, matrixHeight: 16, horizontalRegions: 1, verticalRegions: 1, rsBlockCount: 1),
        SymbolInfo(isRectangular: false, dataCapacity: 22, errorCodewordsPerBlock: 18, matrixWidth: 18, matrixHeight: 18, horizontalRegions: 1, verticalRegions: 1, rsBlockCount: 1),
        SymbolInfo(isRectangular: true, dataCapacity: 22, errorCodewordsPerBlock: 18, matrixWidth: 16, matrixHeight: 10, horizontalRegions: 2, verticalRegions: 1, rsBlockCount: 1),
        SymbolInfo(isRectangular: false, dataCapacity: 30, errorCodewordsPerBlock: 20, matrixWidth: 20, matrixHeight: 20, horizontalRegions: 1, verticalRegions: 1, rsBlockCount: 1),
        SymbolInfo(isRectangular: true, dataCapacity: 32, errorCodewordsPerBlock: 24, matrixWidth: 16, matrixHeight: 14, horizontalRegions: 2, verticalRegions: 1, rsBlockCount: 1),
        SymbolInfo(isRectangular: false, dataCapacity: 36, errorCodewordsPerBlock: 24, matrixWidth: 22, matrixHeight: 22, horizontalRegions: 1, verticalRegions: 1, rsBlockCount: 1),
        SymbolInfo(isRectangular: false, dataCapacity: 44, errorCodewordsPerBlock: 28, matrixWidth: 24, matrixHeight: 24, horizontalRegions: 1, verticalRegions: 1, rsBlockCount: 1),
        SymbolInfo(isRectangular: true, dataCapacity: 49, errorCodewordsPerBlock: 28, matrixWidth: 22, matrixHeight: 14, horizontalRegions: 2, verticalRegions: 1, rsBlockCount: 1),
        SymbolInfo(isRectangular: false, dataCapacity: 62, errorCodewordsPerBlock: 36, matrixWidth: 14, matrixHeight: 14, horizontalRegions: 2, verticalRegions: 2, rsBlockCount: 1),
        SymbolInfo(isRectangular: false, dataCapacity: 86, errorCodewordsPerBlock: 42, matrixWidth: 16, matrixHeight: 16, horizontalRegions: 2, verticalRegions: 2, rsBlockCount: 1),
        SymbolInfo(isRectangular: false, dataCapacity: 114, errorCodewordsPerBlock: 48, matrixWidth: 18, matrixHeight: 18, horizontalRegions: 2, verticalRegions: 2, rsBlockCount: 1),
        SymbolInfo(isRectangular: false, dataCapacity: 144, errorCodewordsPerBlock: 56, matrixWidth: 20, matrixHeight: 20, horizontalRegions: 2, verticalRegions: 2, rsBlockCount: 1),
        SymbolInfo(isRectangular: false, dataCapacity: 174, errorCodewordsPerBlock: 68, matrixWidth: 22, matrixHeight: 22, horizontalRegions: 2, verticalRegions: 2, rsBlockCount: 1),
        SymbolInfo(isRectangular: false, dataCapacity: 204, errorCodewordsPerBlock: 42, matrixWidth: 24, matrixHeight: 24, horizontalRegions: 2, verticalRegions: 2, rsBlockCount: 2),
        SymbolInfo(isRectangular: false, dataCapacity: 280, errorCodewordsPerBlock: 56, matrixWidth: 14, matrixHeight: 14, horizontalRegions: 4, verticalRegions: 4, rsBlockCount: 2),
        SymbolInfo(isRectangular: false, dataCapacity: 368, errorCodewordsPerBlock: 36, matrixWidth: 16, matrixHeight: 16, horizontalRegions: 4, verticalRegions: 4, rsBlockCount: 4),
        SymbolInfo(isRectangular: false, dataCapacity: 456, errorCodewordsPerBlock: 48, matrixWidth: 18, matrixHeight: 18, horizontalRegions: 4, verticalRegions: 4, rsBlockCount: 4),
        SymbolInfo(isRectangular: false, dataCapacity: 576, errorCodewordsPerBlock: 56, matrixWidth: 20, matrixHeight: 20, horizontalRegions: 4, verticalRegions: 4, rsBlockCount: 4),
        SymbolInfo(isRectangular: false, dataCapacity: 696, errorCodewordsPerBlock: 68, matrixWidth: 22, matrixHeight: 22, horizontalRegions: 4, verticalRegions: 4, rsBlockCount: 4),
        SymbolInfo(isRectangular: false, dataCapacity: 816, errorCodewordsPerBlock: 56, matrixWidth: 24, matrixHeight: 24, horizontalRegions: 4, verticalRegions: 4, rsBlockCount: 6),
        SymbolInfo(isRectangular: false, dataCapacity: 1050, errorCodewordsPerBlock: 68, matrixWidth: 18, matrixHeight: 18, horizontalRegions: 6, verticalRegions: 6, rsBlockCount: 6),
        SymbolInfo(isRectangular: false, dataCapacity: 1304, errorCodewordsPerBlock: 62, matrixWidth: 20, matrixHeight: 20, horizontalRegions: 6, verticalRegions: 6, rsBlockCount: 8),
        SymbolInfo(isRectangular: false, dataCapacity: 1558, errorCodewordsPerBlock: 62, matrixWidth: 22, matrixHeight: 22, horizontalRegions: 6, verticalRegions: 6, rsBlockCount: 10)
    ]

    // Algebraic GF(256) tables for ISO 16022 primitive polynomial x^8 + x^5 + x^3 + x^2 + 1 (301)
    private struct GF256Tables: Sendable {
        let exp: [Int]
        let log: [Int]

        init() {
            var expTable = Array(repeating: 0, count: 512)
            var logTable = Array(repeating: 0, count: 256)
            var x = 1
            for i in 0..<255 {
                expTable[i] = x
                logTable[x] = i
                x <<= 1
                if x >= 256 {
                    x ^= 301
                }
            }
            for i in 255..<512 {
                expTable[i] = expTable[i - 255]
            }
            self.exp = expTable
            self.log = logTable
        }

        @inline(__always)
        func multiply(_ a: Int, _ b: Int) -> Int {
            if a == 0 || b == 0 { return 0 }
            return exp[log[a] + log[b]]
        }
    }

    private static let gf = GF256Tables()

    public static func encodeMatrix(
        _ data: Data,
        preferRectangular: Bool = false
    ) -> Barcode2DMatrix? {
        guard !data.isEmpty, let dataWords = encodeHighLevelData(data) else {
            return nil
        }

        let symbol = chooseSymbol(forCodewordCount: dataWords.count, preferRectangular: preferRectangular)
        guard let symbol else { return nil }

        var paddedData = dataWords
        if paddedData.count < symbol.dataCapacity {
            paddedData.append(129) // First pad codeword in ASCII mode
            while paddedData.count < symbol.dataCapacity {
                let pos1Based = paddedData.count + 1
                let r = ((149 * pos1Based) % 253) + 1
                let tmp = 129 + r
                paddedData.append(tmp <= 254 ? tmp : (tmp - 254))
            }
        }

        let fullCodewords = appendReedSolomonECC(dataCodewords: paddedData, symbol: symbol)
        let placed = placeModulesUtah(codewords: fullCodewords, rows: symbol.mappingRows, cols: symbol.mappingCols)
        let finalModules = buildFinalFinderMatrix(placed: placed, symbol: symbol)
        return Barcode2DMatrix(
            width: symbol.symbolWidth,
            height: symbol.symbolHeight,
            modules: finalModules,
            moduleAspectHeight: 1.0,
            quietZoneModules: 2
        )
    }

    // MARK: - 1. High-Level Encodation (ASCII + Digit-Pair + Upper-Shift + Base-256)

    private static func encodeHighLevelData(_ data: Data) -> [Int]? {
        let bytes = Array(data)
        var out: [Int] = []
        var idx = 0

        // Support GS1 DataMatrix FNC1 (232) when payload begins with ASCII 29 (GS) or "]d2"
        if bytes.count >= 3 && bytes[0] == 93 && bytes[1] == 100 && bytes[2] == 50 {
            out.append(232)
            idx = 3
        } else if bytes.first == 29 {
            out.append(232)
            idx = 1
        }

        let hasBinaryRun: Bool = {
            var nonPrintable = 0
            for b in bytes[idx...] {
                if b == 0 || b >= 128 { nonPrintable += 1 }
            }
            return nonPrintable >= 4
        }()

        if hasBinaryRun {
            // Base 256 encodation (latch 231)
            out.append(231)
            let remLen = bytes.count - idx
            guard remLen <= 1555 else { return nil }
            var rawBase256: [Int] = []
            if remLen <= 249 {
                rawBase256.append(remLen)
            } else {
                rawBase256.append((remLen / 250) + 249)
                rawBase256.append(remLen % 250)
            }
            for b in bytes[idx...] {
                rawBase256.append(Int(b))
            }
            for item in rawBase256 {
                let pos1Based = out.count + 1
                let pseudo = ((149 * pos1Based) % 255) + 1
                let sum = item + pseudo
                out.append(sum <= 255 ? sum : (sum - 256))
            }
            return out.count <= 1558 ? out : nil
        }

        while idx < bytes.count {
            let b = bytes[idx]
            if b == 29 {
                out.append(232) // GS1 FNC1 group separator
                idx += 1
            } else if b >= 48 && b <= 57 && (idx + 1) < bytes.count && bytes[idx + 1] >= 48 && bytes[idx + 1] <= 57 {
                let pair = (Int(b) - 48) * 10 + (Int(bytes[idx + 1]) - 48)
                out.append(pair + 130)
                idx += 2
            } else if b >= 128 {
                out.append(235) // Upper Shift
                out.append(Int(b) - 128 + 1)
                idx += 1
            } else {
                out.append(Int(b) + 1)
                idx += 1
            }
        }
        return out.count <= 1558 ? out : nil
    }

    private static func chooseSymbol(forCodewordCount count: Int, preferRectangular: Bool) -> SymbolInfo? {
        if preferRectangular {
            if let rect = symbols.first(where: { $0.isRectangular && $0.dataCapacity >= count }) {
                return rect
            }
        }
        return symbols.first(where: { !$0.isRectangular && $0.dataCapacity >= count })
    }

    // MARK: - 2. Interleaved GF(256) Reed-Solomon Error Correction

    private static func computeRSBlockECC(dataBlock: [Int], eccCount: Int) -> [Int] {
        // Build generator polynomial g(x) = prod_{i=1..eccCount} (x + alpha^i)
        // Stored as [g_0, g_1, ..., g_{eccCount-1}] where g_{eccCount} = 1
        var gen = Array(repeating: 0, count: eccCount + 1)
        gen[0] = 1
        for i in 1...eccCount {
            let root = gf.exp[i]
            for j in stride(from: i, through: 1, by: -1) {
                gen[j] = gen[j - 1] ^ gf.multiply(gen[j], root)
            }
            gen[0] = gf.multiply(gen[0], root)
        }

        // Shift register parity Remainder: ecc[0] is lowest-degree x^0, ecc[eccCount - 1] is highest-degree x^{k-1}
        var ecc = Array(repeating: 0, count: eccCount)
        for d in dataBlock {
            let feedback = d ^ ecc[eccCount - 1]
            for j in stride(from: eccCount - 1, through: 1, by: -1) {
                ecc[j] = ecc[j - 1] ^ gf.multiply(feedback, gen[j])
            }
            ecc[0] = gf.multiply(feedback, gen[0])
        }
        // Emit highest-degree coefficient first per ISO 16022
        return ecc.reversed()
    }

    private static func appendReedSolomonECC(dataCodewords: [Int], symbol: SymbolInfo) -> [Int] {
        let numBlocks = symbol.rsBlockCount
        let eccPerBlock = symbol.errorCodewordsPerBlock
        if numBlocks == 1 {
            return dataCodewords + computeRSBlockECC(dataBlock: dataCodewords, eccCount: eccPerBlock)
        }

        var blocks = (0..<numBlocks).map { b in
            Array(repeating: 0, count: symbol.dataLengthForInterleavedBlock(b))
        }
        for (idx, cw) in dataCodewords.enumerated() {
            let blockIdx = idx % numBlocks
            let posInBlock = idx / numBlocks
            blocks[blockIdx][posInBlock] = cw
        }

        let eccBlocks = blocks.map { computeRSBlockECC(dataBlock: $0, eccCount: eccPerBlock) }
        var totalECC = Array(repeating: 0, count: numBlocks * eccPerBlock)
        let is144Special = (symbol.dataCapacity == 1558 && numBlocks == 10)
        for ePos in 0..<eccPerBlock {
            for b in 0..<numBlocks {
                // ISO 16022 Annex F / Table 7: For 144x144, ECC interleaving rotates block order
                let destIndex = is144Special
                    ? ((b + 8) % 10) + ePos * numBlocks
                    : (b + ePos * numBlocks)
                totalECC[destIndex] = eccBlocks[b][ePos]
            }
        }
        return dataCodewords + totalECC
    }

    // MARK: - 3. ISO/IEC 16022 Annex F Utah L-Shape Module Placement

    private static func placeModulesUtah(codewords: [Int], rows: Int, cols: Int) -> [Bool] {
        var bits = Array(repeating: -1, count: rows * cols)

        func setModule(row: Int, col: Int, codewordIndex: Int, bitFromMSB: Int) {
            var r = row
            var c = col
            if r < 0 {
                r += rows
                c += 4 - ((rows + 4) % 8)
            }
            if c < 0 {
                c += cols
                r += 4 - ((cols + 4) % 8)
            }
            let val = (codewordIndex < codewords.count)
                ? ((codewords[codewordIndex] >> (8 - bitFromMSB)) & 1)
                : 0
            bits[r * cols + c] = val
        }

        func utah(row: Int, col: Int, cw: Int) {
            setModule(row: row - 2, col: col - 2, codewordIndex: cw, bitFromMSB: 1)
            setModule(row: row - 2, col: col - 1, codewordIndex: cw, bitFromMSB: 2)
            setModule(row: row - 1, col: col - 2, codewordIndex: cw, bitFromMSB: 3)
            setModule(row: row - 1, col: col - 1, codewordIndex: cw, bitFromMSB: 4)
            setModule(row: row - 1, col: col, codewordIndex: cw, bitFromMSB: 5)
            setModule(row: row, col: col - 2, codewordIndex: cw, bitFromMSB: 6)
            setModule(row: row, col: col - 1, codewordIndex: cw, bitFromMSB: 7)
            setModule(row: row, col: col, codewordIndex: cw, bitFromMSB: 8)
        }

        func corner1(cw: Int) {
            setModule(row: rows - 1, col: 0, codewordIndex: cw, bitFromMSB: 1)
            setModule(row: rows - 1, col: 1, codewordIndex: cw, bitFromMSB: 2)
            setModule(row: rows - 1, col: 2, codewordIndex: cw, bitFromMSB: 3)
            setModule(row: 0, col: cols - 2, codewordIndex: cw, bitFromMSB: 4)
            setModule(row: 0, col: cols - 1, codewordIndex: cw, bitFromMSB: 5)
            setModule(row: 1, col: cols - 1, codewordIndex: cw, bitFromMSB: 6)
            setModule(row: 2, col: cols - 1, codewordIndex: cw, bitFromMSB: 7)
            setModule(row: 3, col: cols - 1, codewordIndex: cw, bitFromMSB: 8)
        }

        func corner2(cw: Int) {
            setModule(row: rows - 3, col: 0, codewordIndex: cw, bitFromMSB: 1)
            setModule(row: rows - 2, col: 0, codewordIndex: cw, bitFromMSB: 2)
            setModule(row: rows - 1, col: 0, codewordIndex: cw, bitFromMSB: 3)
            setModule(row: 0, col: cols - 4, codewordIndex: cw, bitFromMSB: 4)
            setModule(row: 0, col: cols - 3, codewordIndex: cw, bitFromMSB: 5)
            setModule(row: 0, col: cols - 2, codewordIndex: cw, bitFromMSB: 6)
            setModule(row: 0, col: cols - 1, codewordIndex: cw, bitFromMSB: 7)
            setModule(row: 1, col: cols - 1, codewordIndex: cw, bitFromMSB: 8)
        }

        func corner3(cw: Int) {
            setModule(row: rows - 3, col: 0, codewordIndex: cw, bitFromMSB: 1)
            setModule(row: rows - 2, col: 0, codewordIndex: cw, bitFromMSB: 2)
            setModule(row: rows - 1, col: 0, codewordIndex: cw, bitFromMSB: 3)
            setModule(row: 0, col: cols - 2, codewordIndex: cw, bitFromMSB: 4)
            setModule(row: 0, col: cols - 1, codewordIndex: cw, bitFromMSB: 5)
            setModule(row: 1, col: cols - 1, codewordIndex: cw, bitFromMSB: 6)
            setModule(row: 2, col: cols - 1, codewordIndex: cw, bitFromMSB: 7)
            setModule(row: 3, col: cols - 1, codewordIndex: cw, bitFromMSB: 8)
        }

        func corner4(cw: Int) {
            setModule(row: rows - 1, col: 0, codewordIndex: cw, bitFromMSB: 1)
            setModule(row: rows - 1, col: cols - 1, codewordIndex: cw, bitFromMSB: 2)
            setModule(row: 0, col: cols - 3, codewordIndex: cw, bitFromMSB: 3)
            setModule(row: 0, col: cols - 2, codewordIndex: cw, bitFromMSB: 4)
            setModule(row: 0, col: cols - 1, codewordIndex: cw, bitFromMSB: 5)
            setModule(row: 1, col: cols - 3, codewordIndex: cw, bitFromMSB: 6)
            setModule(row: 1, col: cols - 2, codewordIndex: cw, bitFromMSB: 7)
            setModule(row: 1, col: cols - 1, codewordIndex: cw, bitFromMSB: 8)
        }

        var cw = 0
        var row = 4
        var col = 0

        repeat {
            if row == rows && col == 0 {
                corner1(cw: cw); cw += 1
            }
            if row == rows - 2 && col == 0 && (cols % 4 != 0) {
                corner2(cw: cw); cw += 1
            }
            if row == rows - 2 && col == 0 && (cols % 8 == 4) {
                corner3(cw: cw); cw += 1
            }
            if row == rows + 4 && col == 2 && (cols % 8 == 0) {
                corner4(cw: cw); cw += 1
            }

            repeat {
                if row < rows && col >= 0 && bits[row * cols + col] < 0 {
                    utah(row: row, col: col, cw: cw); cw += 1
                }
                row -= 2
                col += 2
            } while row >= 0 && col < cols

            row += 1
            col += 3

            repeat {
                if row >= 0 && col < cols && bits[row * cols + col] < 0 {
                    utah(row: row, col: col, cw: cw); cw += 1
                }
                row += 2
                col -= 2
            } while row < rows && col >= 0

            row += 3
            col += 1
        } while row < rows || col < cols

        if bits[rows * cols - 1] < 0 {
            bits[rows * cols - 1] = 1
            bits[(rows - 2) * cols + (cols - 2)] = 1
        }
        return bits.map { $0 == 1 }
    }

    private static func buildFinalFinderMatrix(placed: [Bool], symbol: SymbolInfo) -> [Bool] {
        let outW = symbol.symbolWidth
        let outH = symbol.symbolHeight
        let regW = symbol.matrixWidth + 2
        let regH = symbol.matrixHeight + 2
        var out = Array(repeating: false, count: outW * outH)

        for vr in 0..<symbol.verticalRegions {
            let baseY = vr * regH
            for hr in 0..<symbol.horizontalRegions {
                let baseX = hr * regW

                // Top alternating timing row & solid bottom L-finder row
                for dx in 0..<regW {
                    out[baseY * outW + (baseX + dx)] = (dx % 2 == 0)
                    out[(baseY + regH - 1) * outW + (baseX + dx)] = true
                }
                // Solid left L-finder column & right alternating timing column
                for dy in 0..<regH {
                    out[(baseY + dy) * outW + baseX] = true
                    out[(baseY + dy) * outW + (baseX + regW - 1)] = (dy % 2 == 1)
                }

                // Copy inner data region
                for r in 0..<symbol.matrixHeight {
                    let mapRow = vr * symbol.matrixHeight + r
                    for c in 0..<symbol.matrixWidth {
                        let mapCol = hr * symbol.matrixWidth + c
                        if placed[mapRow * symbol.mappingCols + mapCol] {
                            out[(baseY + 1 + r) * outW + (baseX + 1 + c)] = true
                        }
                    }
                }
            }
        }
        return out
    }
}
