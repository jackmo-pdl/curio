import Foundation

// MARK: - Pure Swift 6 ISO/IEC 15438 PDF417 & Compact PDF417 2D Matrix Encoder

public enum BarcodePDF417Encoder {

    // Start pattern (17 modules: 8,1,1,1,1,1,1,3) and full Stop pattern (18 modules: 7,1,1,3,1,1,1,2,1)
    private static let startPatternBits: [Bool] = [
        true, true, true, true, true, true, true, true,
        false, true, false, true, false, true, false, false, false
    ]

    private static let fullStopPatternBits: [Bool] = [
        true, true, true, true, true, true, true,
        false, true, false, false, false, true, false, true, false, false, true
    ]

    private static let compactStopPatternBits: [Bool] = [true]

    // ISO/IEC 15438 Table 1: 3 clusters (0, 3, 6) x 929 codewords stored as little-endian UInt16 (pattern17 = Int(u16) << 1)
    private static let clusterTableBase64: String = [
        "4Op49b76cOo89Z/6YNQ46jDUIKgY1BCo4NZ46771cNY865/1YKw41jCs4K54177rcK4815/rOK4e",
        "13ivvtc8r5/Xvq/9+nDpvPRf+mDSOOme9DDSHOkgpBjSDukQpAzSCKRw07zp3/RgpjjTnukwphzT",
        "j+kYpg7TcKe809/pOKee0xynj9O8p9/TnqePp2DRuOhe9DDRnOhP9CCiGNGO6BCiDNEIogSiYKO4",
        "0d7oMKOc0c/oGKOO0QyjBqO4o97RnKPP0Y6j3qOw0FzoL/QgoZjQTugQoYzQR+gIoYbQBKGD0LCh",
        "3NBv6JihztCMocfQhqGDoe/Qx6GgoFjQLuiQoEzQJ+iIoEbQhKBD0IKg2KDMoMagUKAX6CbQI9BB",
        "oHDlvPJf+WDKOOWe8jDKHOWP8iCUGMoQlHDLvOXf8mCWOMue5TCWHMsYlgyWcJe8y9/lOJeeyxyX",
        "Dpe8l9/Lnpffl2DtuPZe+zDtnPZP+yDaGO2O9hDaDO2H9gjaBu1gybjkXvJg2zDJnORP8jDbnO3P",
        "9iC2EJIMyYfkELYM2wi2YJO4yd7kYLcwk5zJz+Qwt5zbz+0YtwyTDLe4k97JuLeck8/JnLfP2463",
        "3pPet8+Tz7ew7Fz2L/sg2ZjsTvYQ2YzsR/YI2YbsBNkC2bDIXOQv8rDZmMhO5CCzEJHO7EfkELMI",
        "kYbICLOG2YPIApGwkdzIb+Sws5iRzsiYs87Zx8iMs4aRg5Hcke/I3LPOkc6zx5HHs++zoNhY7C72",
        "kNhM7Cf2iNhG7ITYQ+yC2IHYoJBYyC7koLGQkEzIJ+SQsczYZ+yIsYSQQ8iEscPYgrHYkG7I2LHM",
        "kGfIzLHn2Maxw5DDse6x57FQ2CzsF/ZI2CbsRNgj7ELYQdhQkCzIF+TQsEiQJsjIsGbYI8jEsEKQ",
        "wrBBkGyQ7LDmsOOwFuwT7CHYFsgkkGSwYrBhsGDFuOJe8TDFnOIgihjFjuIQigzFCIoEimCLuMXe",
        "4jCLnMXP4hiLjsUMiwaLuIvexZyLz8WOi96Lz4uw5lzzr/kgzZjmTvMQzYzmR/MIzYbmBM2D5rDE",
        "XOIv8bDNmMRO4iCbEInO5kfiEJuMzYbECJsEiQSbsIncxG/isJuYie/mmJvOzcfEjJuGiYab3Inv",
        "xNybzonOm8eJ74nvm6DuWPeu+5DuTPen+4juRveE7kP3gu6gzFjmLvOg3ZDMbvcn85DdzO5n94jd",
        "hMxD5oTdw+6BzKCIWMQu4qCZkIhMxCfioLuQmczMZ+aQu8zd5+5DxIi7hJnDzIS7gYjYiG7E2JnM",
        "iGfE2LvMmefMzLvn3cOIw5nuiO6Z54juu+eZUO4s95f7SO4m90TuI/dC7kHuUMws5hfz0NxIzDf3",
        "yNxm7iPmxNxCzMLcQczB3FCILMQX4tCYSIgmxNC5yJhmzCPEyLnm3EKIxLnCmEGIwZhsiDfE7Jhm",
        "iOy55phjiOa545h3iPe5KO4W9yTuE/ci7iHuKMwW5mjcJMwT5mTcM+5i3CHMYdwoiBbEaJgkiBPE",
        "6LhkmDPM5Lhz3CGI4rhhmOG4dpj2uPO4C/cR7gvmEswRzBSINJh0uBGIMZiwwiCFmMIQhYzCR+EI",
        "hYbCBIWDwrCF3MJv4ZiFzsKMhcfChoWDhdyF78LOhceF74WgxljjrvGQxkzjiMZG44TGQ+OCxqCE",
        "WMIu4aCNkIRu4yfhkI3MxmfjiI2EhEPChI3DxoGE2IRuwtiNzIRnwsyN58bGjcOE7oTujeeE541Q",
        "56zz1/lI56bzROej80LnQedQxizj0M5IxibjyM5m5yPjxM5CxsLOQcbBzlCELMLQjEiEN+PQnciM",
        "ZsYjwsid5s5ChMSdwoxBhMGMbIQ3wuyMZoTsneaMY4TmneOMd4T3jPedqPfW+6T30/ui96H3KOeW",
        "82jvtveT82Tvs/di7yHnYe8oxhbjaM4kxhPj6N5kzjPn5N5z7yHG4t5hzuHeKIQWwmiMJIQTwuic",
        "ZIwzxui95JxzziGE5L3z3mGM4r02hHaMM4T2nHOM9r3znPO9lPfL+5L3kfcU54vzNO+b9zLvEecx",
        "7xTGC+M0zhLGdN4yzhHGct4xznHeFIQLwjSMG8Z0nDKMEYT0vHKcMYzyvHGc8bw7jPu8ifca7xnv",
        "Gs463jneGow6nHq8ebyggpCCTMGIgoSCgoLYgsyCxoLDgu6C54JQw0jDpuFEw6PhQsNBw1CCLMHQ",
        "hmzDJsHIhmbDxIZjw8KGQYLBhmyCN8HshnfD5oZjguOGd4L3hqjjpOOi46HjKMNox7bjk+Fkx7Pj",
        "Yschw2HHKIJohiSCE8HojmSGIoLkjmKGIYLijmGGNoJ2hjOC9o5zhvOO1PPS89HzlOO059vzsueR",
        "47HnFMOL4TTHm+N0zzLHEcNyzzHHcc8UggvBNIYbw3SOMoYRgvSeco4xhvKecY4bgjuGe477nur7",
        "6fvK89r3yfPZ94rjmueJ47rvmee57wrDGscJwzrPGcd637D6XP0g9Zj6Tv0Q9Yz6R/0I9Yb6BPWD",
        "+gL1sPXc+m/9IOuY9c76EOuM9cf6COuG9QTrg/UC67Dr3PXv+iDXmOvO9RDXjOvH9QjXhusE14Pr",
        "Atew19zr7/Ugr5jXzusQr4zXx+sIr4bXBK+D17Cv3Nfv65ivzteMr8fXhq/cr+/Xzq/Hr6D0WPou",
        "/ZD0TPon/Yj0RvqE9EP6gvSB9KDp2PRu+pDpzPRn+ojpxvSE6cP0gumB6aDT2Onu9JDTzOnn9IjT",
        "xumE08PpgtOB06Cn2NPu6ZCnzNPn6YinxtOEp8PTgqfYp+7TzKfn08anw6fup+enUPQs+hf9SPQm",
        "+kT0I/pC9EH00Ohs9Df6yOhm9MToY/TC6MHo0NHs6Hf0yNHm6MTR4+jC0cHR0KPs0ffoyKPm0cSj",
        "49HCo8Gj7KP30eaj46P3oyj0Fvok9BP6IvQh9GjoNvRk6DP0Yuhh6OjQdujk0HPo4tDh0Oih9tDk",
        "ofPQ4qHhofah86EU9Av6EvQR9DToG/Qy6DHodNA76HLQcdD0oHvQ8qDxoAr0CfQa6BnoOtA50KDy",
        "WPmu/JDyTPmn/IjyRvmE8kP5gvKB8qDl2PJu+ZDlzPJn+YjlxvKE5cPyguWB5aDL2OXu8pDLzOXn",
        "8ojLxuWEy8PlgsuBy6CX2Mvu5ZCXzMvn5YiXxsuEl8PLgpfYl+7LzJfny8aXw5ful+eXUPus/fi1",
        "SPum/fy0RPuj/X60QvtB+1DyLPmX/ND2SPK3/cj2Zvsj+cT2QvLC9kHywfbQ5GzyN/nQ7cjkZvLI",
        "7eb2Y/LE7cLkwu3B5MHt0Mns5Hfy0NvIyebkyNvm7ePkxNvCycLbwcnB29CT7Mn35NC3yJPmyci3",
        "5tvjycS3wpPCt8GT7JP3yey35pPmt+OT47f3kyj7lv38siT7k/1+siL7P7Ih+yjyFvlo9iTyE/lk",
        "9jP7YvYh8mH2aOQ28ujsZOQz8uTsc/bi7GHk4ezoyHbk6NnkyHPk5Nnz7OLZ4cjh2eiR9sjos+SR",
        "88jks/PZ4rPhkeGz9pH2s/OR87MU+4v9frES+z+xEfsU8gv5NPYb+zL2EfIx9jTkG/J07DLkcuwx",
        "5HHsdMg75PTYe+zy2HHI8dj0kHvI9LHykPKx8ZDxsfuQ+7EK+7+wCfsK8hr2CfIZ9hrkOuwZ5Dns",
        "Osh62DnIedh6kPqweZD5sAX7BfIN9g3kHewdyD3YUPGs+Ff8SPGm+ETxo/hC8UHx0OJs8bf4yOJm",
        "8cTiY/HC4sHi0MXs4nfxyMXm4sTF4+LCxcHF0IvsxffiyIvmxcSL48XCi8GL7Iv3xeaL44v3i6j5",
        "1vz8mqT50/x+mqL5P5qh+Sjxlvho8yTxk/hk87P5YvMh8WHzaOI28ejmZOIz8eTmc/Pi5mHi4ebo",
        "xHbi6M3kxHPi5M3z5uLN4cThzeiJ9sTom+SJ88Tkm/PN4pvhieGb9on2m/OJ85vU/fi6ft3S/Xy6",
        "P93R/T66H7qU+cv8fpm0+9v9frs/mbL7kfk/u7H7FPGL+DTzEvF097v7EfFy9zHzcfc04hvxdOYy",
        "4vTucuYx4vLucebx7nTEO+L0zHLE9N3yzHHE8t3xzPHd9Ih7xPSZ8oj0u/KZ8Yjyu/GZ8bv7iPuZ",
        "yv18ub/cyf0+uR+5ivm/mJr7ifm/uZn7CvEa8wnxOvcZ8zn3GuI65hnieu455nnuOsR6zDnE+tx5",
        "zPnceoj6mHmI+rn5mPm5xf2+uJ+4hfmN+wXxDfMd9w3iHeY97h3EPcx93D2IfZj9uF+4qPBW+KTw",
        "U/ii8KHwaOG28GThs/Bi4WHh6MJ24eTCc+HiwuHC6IX2wuSF88LiheGF9oXzhdT4a/x+jdL4P43R",
        "+JTwS/i08ZLwsvGR8LHxNOGb8HTjMuFy4zHhceN0wjvh9MZywvLGccLxxvSEe8L0jfKE8o3xhPGN",
        "+4T7jer8fJ2/zun8Pp0fncr4v4za+cn4v53Z+YrwmvGJ8LrzmfG58xrhOuMZ4XrnOeN55zrCesY5",
        "wvrOecb5znqE+ox5hPqd+Yz5nXi9vt48vZ/eHr0PveX8vpzt/b69n5yfvcX4zfnd+4XwjfGd8733",
        "DeEd4z3nfe8dwj3Gfc793j2EfYz9nLy8X96evI+8X5zfvF68T7wvvFTwUvBR8LTgW/Cy4LHgdMG7",
        "4HLBccH0gnvB8oLxgvuCavi/hmn4SvDa8Enw2fCa4LrhmeC54TrBesM5wXnDeoL6hnmC+YZ1/L6O",
        "n45l+O34RfDN8N3xjeCd4b3jHcE9w33HPYJ9hv2OvJ5fz56ej55fjt+euL5e35y+T9+Ovoe+Xp7e",
        "vk+ez75cvi/fTr5Hvi+eb74uvie+F75a4FngusC5wHqBeYFt8E3g3eCdwL3BPYF9g1+HXo9Pj1yf",
        "r89On0efL49vn1i/rt9Mv6ffRr9Dvy6fbr8nn2e/LL+X3ya/I78Xnze/Fr8Tv6+Hro+nj6yf18+m",
        "n6Ofl4+3n5afk5/w1fzq4Kn41H7q8Kh81D/qeKg+1DyoaP3wrfzWZP34rH7WYv18rD/WYf0+rOj6",
        "dv38ruT6c/1+ruL6P67h+uj19vrk9fP64vXh9ejr9vXk6/P14uvh6+jX9uvk1/Pr4tfgpfjSfunw",
        "pHzSP+l4pD7SPKQf0h6kNP34pn7TMv18pj/TMf0+ph+mdPo7/X6ncvo/p3H69PR7+vL08fT06fv0",
        "8unx6fTT++ny0/HT8KJ80b/oeKI+0TyiH9Eeog+iGv18o7/RGf0+ox+jOvq/ozn6evR59Pro+ej6",
        "0fnReKG+0Dyhn9AeoQ+hDf2+oZ+hHfo99H3ovKBf0J6gj6DfoF6gT6DglfjKfuXwlHzKP+V4lD7K",
        "PJQfyh6UtPz4ln7Lsvx8lj/Lsfw+lh+WdPm7/H6Xcvk/l3H59PJ7+fLy8fL05fvy8uXx5fTL++Xy",
        "y/HL8Np87b/24LR42j7tcLQ82h/tOLQe2hy0D9oOtPCSfMm/5PC2eJI+yXi2PtsfyTy2HpIetg+S",
        "D7aa/HyTv8m6/Zn8fLc+k7n9Prcfkx+3Ovm/k3r7Ofm/t3n7evL69nny+fb65Prt+eT57frJ+cng",
        "snjZvuxwsjzZn+w4sh7ZHLIP2Q6yB7J4kb7IeLM8kZ/IPLOf2R6zD5EPs438vpGd/b6zn5Gfsx35",
        "Pfs98n32feT97P3IcLG82F/sOLGe2Byxj9gOsQexvJBfyLyxnpCesY+Qj7HfkN+xuLBe2JywT9iO",
        "sIewXpDesE+Qz7BcsC/YTrBHsC+Qb7AusCew8Ip8xb/ieIo+xTyKH8Ueig+KWvx8i7/FWfw+ix+L",
        "uvi/i7n4evF58fri+eL6xfnF4Jp4zb7mcJo8zZ/mOJoezRyaD80OmgeaeIm+xHibPImfxDybn80e",
        "mw+JD5tN/L6J3fy+m5+Jn5ud+L35PfF9833i/eb9xHDdvO5f92C6ON2e7jC6HN2P7hi6Dt0Mugfd",
        "BrpwmbzMX+ZwuziZnsw4u57dj8wcuw6ZDrsHmQe7vIhfxLyZnoi8u56Zj4ieu4+Zj7vfiN+Z37tg",
        "ubjcXu4wuZzcT+4YuY7cDLmH3Aa5A7m4mF7MuLmcmE/MnLnP3I65h5iHuV6I3phPiN65z5jPubC4",
        "XNwv7pi4TtyMuEfchriDuFyYL8zcuE6YzrhHmMe4L4hvmO+4WLgu3Ey4J9xGuEO4LphuuCeYZ7gs",
        "uBfcJrgjuBeYN7gWuBO4eIW+wjyFn8IehQ+FvoWfhV34vfB94f3CcI28xl/jOI2exhyNj8YOjQeN",
        "vIRfwryNnoSejY+Ej43fhN+NYJ24zl7nMJ2czk/nGJ2Ozgydh84GnQOduIxexridnIxPxpydjoyO",
        "nYeMh51ehN6MT4Tenc+Mz52w3lzvr/cgvZjeTu8QvYzeR+8IvYbeBL2D3gK9sJxczi/nsL2YnE7O",
        "mL3O3kfOjL2GnIa9g5yDvVyML8bcnE6M3L3OnEeMzr3HnMe9L4RvjO+c772gvFjeLu+QvEzeJ++I",
        "vEbehLxD3oK8gbxYnC7O2LxMnCfOzLxn3sa8Q5zDvC6MbpwnjO68Z5znvFC8LN4X70i8Jt5EvCPe",
        "QrxBvCycF85svCacZrwjnGO8F4w3nHe8KLwW3iS8E94ivCG8Fpw2vBOcM7wUvAveErwRvAucG7y8",
        "gl/BnoKPgt+CuIZew5yGT8OOhoeGXoLehk+Cz4awjlzHr+OYjk7HjI5Hx4aOg45chi/D3I5Ohs6O",
        "R4bHji+Cb4bvjqCeWM+u55CeTM+n54ieRs+EnkPPgp6BnliOLsfYnkyOJ8fMnmfPxp5DjsOeLoZu",
        "jieG7p5njueeUN+s79f3SN+m70Tfo+9C30HfUJ4sz5fn0L5InibPyL5m3yPPxL5CnsK+QZ7BviyO",
        "F8dsniaO7L5mniOO5r5jnuO+F4Y3jnee974o35bvJN+T7yLfId8onhbPaL4knhPPZL4z32K+IZ5h",
        "vhaONp4Tjna+M55zvhTfi+8S3xHfFJ4LzzS+Ep4yvhGeMb4LjhueO74K3wnfCp4avgmeGb5egU+B",
        "XIOvwU6DR4MvgW+DWIeuw0yHp8NGh0OHLoNuhyeDZ4dQj6zH1+NIj6bHRI+jx0KPQY8sh5fDbI+3",
        "x2aPI4djjxeDN4d3j6jP1uekz9Pnos+hzyiPlsdon7bPk8dknyKPYp8hj2GfFoc2jxOHdp8zj3Of",
        "1O/r99Lv0e+Uz8vntN+Sz7Lfkc+x3xSPi8c0nxKPdL8ynxGPcr8xn3G/C4cbjzufe7/K78nvis+a",
        "34nPmd8KjxqfCY86vxmfOb/F74XPjd8Fjw2fHb+ugaeBrIPXwaaDo4OXgbeDqIfWw6SH08Oih6GH",
        "loO2h5ODs4fUx+vj0sfRx5SHy8O0j9vHso+Rh7GPi4Obh7uP6ufp58rH2s/Jx9nPioeaj4mHup+Z",
        "j7mf5efFx83PhYeNj52f1oHTgdSD68HSg9GDy4Hbg+rD6cPKg9qHyYPZh/Xj"
    ].joined()

    private static let clusterPatterns: [[Bool]] = {
        guard let raw = Data(base64Encoded: clusterTableBase64), raw.count == 2787 * 2 else {
            return []
        }
        var decoded: [[Bool]] = []
        decoded.reserveCapacity(2787)
        for i in 0..<2787 {
            let lo = Int(raw[i * 2])
            let hi = Int(raw[i * 2 + 1])
            let p17 = ((hi << 8) | lo) << 1
            var bits = Array(repeating: false, count: 17)
            for b in 0..<17 {
                bits[b] = ((p17 >> (16 - b)) & 1) == 1
            }
            decoded.append(bits)
        }
        return decoded
    }()

    public static func canEncode(_ data: Data, options: BarcodePDF417Options = .standard) -> Bool {
        guard !data.isEmpty,
              let highLevel = encodeHighLevelCodewords(Array(data), mode: options.compactionMode) else {
            return false
        }
        return resolveDimensions(dataWordCountWithoutLength: highLevel.count, options: options) != nil
    }

    public static func encodeMatrix(_ data: Data, options: BarcodePDF417Options = .standard) -> Barcode2DMatrix? {
        guard !data.isEmpty,
              clusterPatterns.count == 2787,
              let highLevel = encodeHighLevelCodewords(Array(data), mode: options.compactionMode),
              let dims = resolveDimensions(dataWordCountWithoutLength: highLevel.count, options: options) else {
            return nil
        }

        let cols = dims.columns
        let rows = dims.rows
        let eccLevel = dims.eccLevel
        let eccCount = 1 << (eccLevel + 1)
        let totalCells = cols * rows
        let symbolDataLength = totalCells - eccCount
        guard symbolDataLength >= 1 + highLevel.count, symbolDataLength <= 928 else {
            return nil
        }

        // Codeword 0 is the Symbol Length Descriptor (total data + pad codewords, excluding ECC)
        var dataWords: [Int] = [symbolDataLength]
        dataWords.reserveCapacity(totalCells)
        dataWords.append(contentsOf: highLevel)
        while dataWords.count < symbolDataLength {
            dataWords.append(900) // ISO 15438 pad codeword
        }

        let eccWords = computeMod929ECC(dataWords: dataWords, eccLevel: eccLevel)
        let allWords = dataWords + eccWords
        guard allWords.count == totalCells else { return nil }

        let stopBits = options.isCompact ? compactStopPatternBits : fullStopPatternBits
        // Width per row: Start(17) + LeftInd(17) + Cols*17 + [RightInd(17) if !isCompact] + Stop(18 or 1)
        let rowWidth = 17 + 17 + (cols * 17) + (options.isCompact ? 0 : 17) + stopBits.count
        var matrixBits: [Bool] = []
        matrixBits.reserveCapacity(rowWidth * rows)

        let a = (rows - 1) / 3
        let b = eccLevel * 3 + ((rows - 1) % 3)
        let c = cols - 1

        for r in 0..<rows {
            let clusterIdx = r % 3 // 0 -> Cluster 0, 1 -> Cluster 3, 2 -> Cluster 6
            let clusterOffset = clusterIdx * 929
            let rowGroup = 30 * (r / 3)

            let leftIndicator: Int
            let rightIndicator: Int
            switch clusterIdx {
            case 0:
                leftIndicator = rowGroup + a
                rightIndicator = rowGroup + c
            case 1:
                leftIndicator = rowGroup + b
                rightIndicator = rowGroup + a
            default:
                leftIndicator = rowGroup + c
                rightIndicator = rowGroup + b
            }

            matrixBits.append(contentsOf: startPatternBits)
            matrixBits.append(contentsOf: clusterPatterns[clusterOffset + leftIndicator])

            let rowBase = r * cols
            for col in 0..<cols {
                let cw = allWords[rowBase + col]
                matrixBits.append(contentsOf: clusterPatterns[clusterOffset + cw])
            }

            if !options.isCompact {
                matrixBits.append(contentsOf: clusterPatterns[clusterOffset + rightIndicator])
            }
            matrixBits.append(contentsOf: stopBits)
        }

        return Barcode2DMatrix(
            width: rowWidth,
            height: rows,
            modules: matrixBits,
            moduleAspectHeight: options.moduleHeightRatio,
            quietZoneModules: 3
        )
    }

    // MARK: - 1. Grid & ECC Sizing (ISO/IEC 15438 Section 5.2 & Table 5 Recommended ECC)

    private static func recommendedECCLevel(forDataCodewords n: Int) -> Int {
        switch n {
        case ..<41: return 2
        case 41...160: return 3
        case 161...320: return 4
        default: return 5
        }
    }

    private static func resolveDimensions(
        dataWordCountWithoutLength rawCount: Int,
        options: BarcodePDF417Options
    ) -> (columns: Int, rows: Int, eccLevel: Int)? {
        let minDataWords = 1 + rawCount
        let requestedECC = options.errorCorrectionLevel ?? recommendedECCLevel(forDataCodewords: minDataWords)
        let eccLevel = max(0, min(8, requestedECC))
        let eccCount = 1 << (eccLevel + 1)
        let requiredTotal = minDataWords + eccCount
        guard minDataWords <= 928, requiredTotal <= 928 + eccCount else { return nil }

        if let fixedCols = options.dataColumns, let fixedRows = options.rows {
            let cols = max(1, min(30, fixedCols))
            let minNeededRows = max(3, (requiredTotal + cols - 1) / cols)
            let rows = max(minNeededRows, min(90, max(3, fixedRows)))
            let total = cols * rows
            guard rows <= 90, total >= requiredTotal, (total - eccCount) <= 928 else { return nil }
            return (cols, rows, eccLevel)
        }

        if let fixedCols = options.dataColumns {
            let cols = max(1, min(30, fixedCols))
            let neededRows = max(3, (requiredTotal + cols - 1) / cols)
            guard neededRows <= 90, (cols * neededRows - eccCount) <= 928 else { return nil }
            return (cols, neededRows, eccLevel)
        }

        if let fixedRows = options.rows {
            let requestedRows = max(3, min(90, fixedRows))
            let neededCols = max(1, (requiredTotal + requestedRows - 1) / requestedRows)
            if neededCols <= 30 && (neededCols * requestedRows - eccCount) <= 928 {
                return (neededCols, requestedRows, eccLevel)
            }
            let cols = min(30, neededCols)
            let expandedRows = max(requestedRows, (requiredTotal + cols - 1) / cols)
            guard expandedRows <= 90, (cols * expandedRows - eccCount) <= 928 else { return nil }
            return (cols, expandedRows, eccLevel)
        }

        // Auto-select columns & rows targeting ~3.5:1 overall symbol aspect ratio
        var best: (cols: Int, rows: Int, score: Double)?
        for cols in 1...30 {
            let rows = max(3, (requiredTotal + cols - 1) / cols)
            guard rows <= 90 else { continue }
            let symbolDataLen = cols * rows - eccCount
            guard symbolDataLen >= minDataWords, symbolDataLen <= 928 else { continue }

            let totalWidthModules = Double((cols + (options.isCompact ? 2 : 4)) * 17)
            let totalHeightModules = Double(rows) * options.moduleHeightRatio
            let aspect = totalWidthModules / max(1.0, totalHeightModules)
            let padPenalty = Double(symbolDataLen - minDataWords) * 0.04
            let score = abs(aspect - 3.4) + padPenalty
            if best == nil || score < best!.score {
                best = (cols, rows, score)
            }
        }
        guard let chosen = best else { return nil }
        return (chosen.cols, chosen.rows, eccLevel)
    }

    // MARK: - 2. High-Level Compaction (Auto, Text, Byte, Numeric)

    private static func encodeHighLevelCodewords(
        _ bytes: [UInt8],
        mode: BarcodePDF417CompactionMode
    ) -> [Int]? {
        // Prepend ISO/IEC 15438 ECI 000026 (UTF-8: [927, 26]) whenever non-ASCII UTF-8 bytes are present
        let eciPrefix: [Int] = bytes.contains(where: { $0 >= 128 }) ? [927, 26] : []

        switch mode {
        case .byte:
            var out: [Int] = eciPrefix
            encodeByteSegment(bytes, start: 0, count: bytes.count, into: &out)
            return out
        case .numeric:
            guard bytes.allSatisfy({ $0 >= 48 && $0 <= 57 }) else {
                var fallback: [Int] = eciPrefix
                encodeByteSegment(bytes, start: 0, count: bytes.count, into: &fallback)
                return fallback
            }
            var out: [Int] = [902]
            encodeNumericSegment(bytes, start: 0, count: bytes.count, into: &out)
            return out
        case .text:
            var out: [Int] = eciPrefix
            if bytes.allSatisfy({ isTextCompactionEncodable($0) }) {
                _ = encodeTextSegment(bytes, start: 0, count: bytes.count, initialSubmode: .alpha, into: &out)
            } else {
                encodeAutoSegments(bytes, into: &out)
            }
            return out
        case .auto:
            var out: [Int] = eciPrefix
            encodeAutoSegments(bytes, into: &out)
            return out
        }
    }

    private enum TextSubmode {
        case alpha, lower, mixed, punct
    }

    private static let mixedMap: [UInt8: Int] = {
        let chars: [UInt8] = Array("0123456789&\r\t,:#-.$/+%*=^".utf8)
        var dict: [UInt8: Int] = [:]
        for (idx, b) in chars.enumerated() { dict[b] = idx }
        dict[32] = 26 // Space
        return dict
    }()

    private static let punctMap: [UInt8: Int] = {
        let chars: [UInt8] = Array(";<>@[\\]_`~!\r\t,:\n-.$/\"|*()?{}'".utf8)
        var dict: [UInt8: Int] = [:]
        for (idx, b) in chars.enumerated() { dict[b] = idx }
        return dict
    }()

    private static func isTextCompactionEncodable(_ b: UInt8) -> Bool {
        if b == 32 || (b >= 65 && b <= 90) || (b >= 97 && b <= 122) { return true }
        return mixedMap[b] != nil || punctMap[b] != nil
    }

    private static func countConsecutiveDigits(_ bytes: [UInt8], from start: Int) -> Int {
        var i = start
        while i < bytes.count && bytes[i] >= 48 && bytes[i] <= 57 { i += 1 }
        return i - start
    }

    private static func countConsecutiveTextEncodable(_ bytes: [UInt8], from start: Int) -> Int {
        var i = start
        while i < bytes.count {
            let digits = countConsecutiveDigits(bytes, from: i)
            if digits >= 13 { break }
            if !isTextCompactionEncodable(bytes[i]) { break }
            i += 1
        }
        return i - start
    }

    private static func encodeAutoSegments(_ bytes: [UInt8], into out: inout [Int]) {
        // Initial PDF417 mode is Text Compaction (Alpha sub-mode)
        var currentMode = 0 // 0 = Text, 1 = Byte, 2 = Numeric
        var textSubmode: TextSubmode = .alpha
        var idx = 0

        while idx < bytes.count {
            let digitRun = countConsecutiveDigits(bytes, from: idx)
            if digitRun >= 13 {
                out.append(902) // Latch to Numeric
                encodeNumericSegment(bytes, start: idx, count: digitRun, into: &out)
                idx += digitRun
                currentMode = 2
                textSubmode = .alpha
                continue
            }

            let textRun = countConsecutiveTextEncodable(bytes, from: idx)
            if textRun >= 5 || (textRun > 0 && idx + textRun == bytes.count && currentMode == 0) {
                if currentMode != 0 {
                    out.append(900) // Latch back to Text (Alpha)
                    textSubmode = .alpha
                    currentMode = 0
                }
                textSubmode = encodeTextSegment(bytes, start: idx, count: textRun, initialSubmode: textSubmode, into: &out)
                idx += textRun
                continue
            }

            // Determine byte run until at least 13 digits or >= 5 text chars
            var byteEnd = idx + 1
            while byteEnd < bytes.count {
                if countConsecutiveDigits(bytes, from: byteEnd) >= 13 { break }
                if countConsecutiveTextEncodable(bytes, from: byteEnd) >= 5 { break }
                byteEnd += 1
            }
            let byteCount = byteEnd - idx
            if byteCount == 1 && currentMode == 0 {
                // Single-byte shift 913 preserves Text submode (ideal for AAMVA 0x1E RS separator!)
                out.append(913)
                out.append(Int(bytes[idx]))
            } else {
                encodeByteSegment(bytes, start: idx, count: byteCount, into: &out)
                currentMode = 1
                textSubmode = .alpha
            }
            idx = byteEnd
        }
    }

    private static func encodeTextSegment(
        _ bytes: [UInt8],
        start: Int,
        count: Int,
        initialSubmode: TextSubmode,
        into out: inout [Int]
    ) -> TextSubmode {
        var submode = initialSubmode
        var subValues: [Int] = []
        subValues.reserveCapacity(count * 2)

        func inAlpha(_ b: UInt8) -> Int? {
            if b >= 65 && b <= 90 { return Int(b - 65) }
            if b == 32 { return 26 }
            return nil
        }

        func inLower(_ b: UInt8) -> Int? {
            if b >= 97 && b <= 122 { return Int(b - 97) }
            if b == 32 { return 26 }
            return nil
        }

        for pos in start..<(start + count) {
            let b = bytes[pos]
            let nextB: UInt8? = (pos + 1 < start + count) ? bytes[pos + 1] : nil

            switch submode {
            case .alpha:
                if let v = inAlpha(b) {
                    subValues.append(v)
                } else if let v = inLower(b) {
                    subValues.append(27); submode = .lower; subValues.append(v)
                } else if let v = mixedMap[b] {
                    subValues.append(28); submode = .mixed; subValues.append(v)
                } else if let v = punctMap[b] {
                    subValues.append(29); subValues.append(v) // Punctuation shift
                }

            case .lower:
                if let v = inLower(b) {
                    subValues.append(v)
                } else if let v = inAlpha(b) {
                    if let nb = nextB, inAlpha(nb) != nil {
                        // Lower -> Mixed (28) -> Alpha (28) latch for 2+ uppercase chars
                        subValues.append(28); subValues.append(28); submode = .alpha; subValues.append(v)
                    } else {
                        subValues.append(27); subValues.append(v) // Alpha shift
                    }
                } else if let v = mixedMap[b] {
                    subValues.append(28); submode = .mixed; subValues.append(v)
                } else if let v = punctMap[b] {
                    subValues.append(29); subValues.append(v)
                }

            case .mixed:
                if let v = mixedMap[b] {
                    subValues.append(v)
                } else if let v = inAlpha(b) {
                    subValues.append(28); submode = .alpha; subValues.append(v)
                } else if let v = inLower(b) {
                    subValues.append(27); submode = .lower; subValues.append(v)
                } else if let v = punctMap[b] {
                    if let nb = nextB, punctMap[nb] != nil {
                        subValues.append(25); submode = .punct; subValues.append(v)
                    } else {
                        subValues.append(29); subValues.append(v)
                    }
                }

            case .punct:
                if let v = punctMap[b] {
                    subValues.append(v)
                } else {
                    subValues.append(29); submode = .alpha
                    if let v = inAlpha(b) {
                        subValues.append(v)
                    } else if let v = inLower(b) {
                        subValues.append(27); submode = .lower; subValues.append(v)
                    } else if let v = mixedMap[b] {
                        subValues.append(28); submode = .mixed; subValues.append(v)
                    }
                }
            }
        }

        if subValues.count % 2 != 0 {
            subValues.append(29) // Pad odd sub-codeword slot with 29
        }
        for i in stride(from: 0, to: subValues.count, by: 2) {
            out.append(subValues[i] * 30 + subValues[i + 1])
        }
        return submode
    }

    private static func encodeByteSegment(_ bytes: [UInt8], start: Int, count: Int, into out: inout [Int]) {
        guard count > 0 else { return }
        out.append((count % 6 == 0) ? 924 : 901)
        var idx = start
        let end = start + count
        while idx + 6 <= end {
            var acc: UInt64 = 0
            for k in 0..<6 {
                acc = (acc << 8) | UInt64(bytes[idx + k])
            }
            var group = [0, 0, 0, 0, 0]
            for k in stride(from: 4, through: 0, by: -1) {
                group[k] = Int(acc % 900)
                acc /= 900
            }
            out.append(contentsOf: group)
            idx += 6
        }
        while idx < end {
            out.append(Int(bytes[idx]))
            idx += 1
        }
    }

    private static func encodeNumericSegment(_ bytes: [UInt8], start: Int, count: Int, into out: inout [Int]) {
        var idx = start
        let end = start + count
        while idx < end {
            let chunkLen = min(44, end - idx)
            // Arbitrary-precision base-10 ("1" + digits) to base-900 conversion
            var decimalDigits: [Int] = [1]
            decimalDigits.reserveCapacity(chunkLen + 1)
            for k in 0..<chunkLen {
                decimalDigits.append(Int(bytes[idx + k] - 48))
            }

            var base900Reversed: [Int] = []
            var limbs = decimalDigits
            while !limbs.isEmpty {
                var rem = 0
                var quotient: [Int] = []
                quotient.reserveCapacity(limbs.count)
                for d in limbs {
                    let cur = rem * 10 + d
                    let q = cur / 900
                    rem = cur % 900
                    if !quotient.isEmpty || q > 0 {
                        quotient.append(q)
                    }
                }
                base900Reversed.append(rem)
                limbs = quotient
            }
            out.append(contentsOf: base900Reversed.reversed())
            idx += chunkLen
        }
    }

    // MARK: - 3. Mod-929 Reed-Solomon Error Correction (ISO/IEC 15438 Annex A)

    private static func computeMod929ECC(dataWords: [Int], eccLevel: Int) -> [Int] {
        let k = 1 << (eccLevel + 1)
        // Build generator polynomial g(x) = prod_{i=1..k} (x - 3^i) mod 929
        // gen[0..k], where gen[k] = 1
        var gen = Array(repeating: 0, count: k + 1)
        gen[0] = 1
        var powerOf3 = 1
        for deg in 1...k {
            powerOf3 = (powerOf3 * 3) % 929
            let negRoot = (929 - powerOf3) % 929
            for j in stride(from: deg, through: 1, by: -1) {
                gen[j] = (gen[j - 1] + gen[j] * negRoot) % 929
            }
            gen[0] = (gen[0] * negRoot) % 929
        }

        // Remainder register ecc[0..k-1] where ecc[k-1] is x^{k-1}
        var ecc = Array(repeating: 0, count: k)
        for cw in dataWords {
            let t = (cw + ecc[k - 1]) % 929
            for j in stride(from: k - 1, through: 1, by: -1) {
                // Subtract t * gen[j] mod 929
                let prod = (t * gen[j]) % 929
                ecc[j] = (ecc[j - 1] + 929 - prod) % 929
            }
            let prod0 = (t * gen[0]) % 929
            ecc[0] = (929 - prod0) % 929
        }

        // Negate remainder coefficients mod 929 and emit highest-degree first so c(3^i) == 0 mod 929
        return ecc.reversed().map { (929 - $0) % 929 }
    }
}
