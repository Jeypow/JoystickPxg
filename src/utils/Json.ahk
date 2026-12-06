#Requires AutoHotkey v2.0

/**
 * Parser e serializer JSON leve em AutoHotkey v2 puro (sem dependências externas).
 * Objetos JSON são convertidos em Map() e arrays em Array().
 */
class Json {
    static Parse(text) {
        if !(text is String)
            throw TypeError("Json.Parse espera uma String.")
        pos := 1
        len := StrLen(text)
        Json._SkipWs(text, &pos, len)
        if (pos > len)
            throw ValueError("JSON vazio.")
        val := Json._ParseValue(text, &pos, len)
        Json._SkipWs(text, &pos, len)
        if (pos <= len)
            throw ValueError("Conteúdo inesperado após o fim do JSON na posição " pos ".")
        return val
    }

    static Stringify(val, indent := 2) {
        return Json._Serialize(val, indent, 0)
    }

    static _SkipWs(text, &pos, len) {
        while (pos <= len) {
            ch := SubStr(text, pos, 1)
            if (ch = " " || ch = "`t" || ch = "`r" || ch = "`n")
                pos += 1
            else
                break
        }
    }

    static _ParseValue(text, &pos, len) {
        Json._SkipWs(text, &pos, len)
        if (pos > len)
            throw ValueError("Fim inesperado do JSON.")

        ch := SubStr(text, pos, 1)
        if (ch = "{")
            return Json._ParseObject(text, &pos, len)
        if (ch = "[")
            return Json._ParseArray(text, &pos, len)
        if (ch = '"')
            return Json._ParseString(text, &pos, len)
        if (ch = "t" && SubStr(text, pos, 4) == "true") {
            pos += 4
            return true
        }
        if (ch = "f" && SubStr(text, pos, 5) == "false") {
            pos += 5
            return false
        }
        if (ch = "n" && SubStr(text, pos, 4) == "null") {
            pos += 4
            return ""
        }
        if (ch = "-" || (Ord(ch) >= 48 && Ord(ch) <= 57))
            return Json._ParseNumber(text, &pos, len)

        throw ValueError("Token JSON inválido '" ch "' na posição " pos ".")
    }

    static _ParseObject(text, &pos, len) {
        obj := Map()
        pos += 1 ; pula '{'
        Json._SkipWs(text, &pos, len)
        if (pos <= len && SubStr(text, pos, 1) = "}") {
            pos += 1
            return obj
        }
        loop {
            Json._SkipWs(text, &pos, len)
            if (pos > len || SubStr(text, pos, 1) != '"')
                throw ValueError("Esperava chave string no objeto JSON na posição " pos ".")
            key := Json._ParseString(text, &pos, len)
            Json._SkipWs(text, &pos, len)
            if (pos > len || SubStr(text, pos, 1) != ":")
                throw ValueError("Esperava ':' após chave '" key "' na posição " pos ".")
            pos += 1
            obj[key] := Json._ParseValue(text, &pos, len)
            Json._SkipWs(text, &pos, len)
            if (pos > len)
                throw ValueError("Objeto JSON não fechado.")
            sep := SubStr(text, pos, 1)
            if (sep = "}") {
                pos += 1
                return obj
            }
            if (sep != ",")
                throw ValueError("Esperava ',' ou '}' no objeto JSON na posição " pos ".")
            pos += 1
        }
    }

    static _ParseArray(text, &pos, len) {
        arr := []
        pos += 1 ; pula '['
        Json._SkipWs(text, &pos, len)
        if (pos <= len && SubStr(text, pos, 1) = "]") {
            pos += 1
            return arr
        }
        loop {
            arr.Push(Json._ParseValue(text, &pos, len))
            Json._SkipWs(text, &pos, len)
            if (pos > len)
                throw ValueError("Array JSON não fechado.")
            sep := SubStr(text, pos, 1)
            if (sep = "]") {
                pos += 1
                return arr
            }
            if (sep != ",")
                throw ValueError("Esperava ',' ou ']' no array JSON na posição " pos ".")
            pos += 1
        }
    }

    static _ParseString(text, &pos, len) {
        pos += 1 ; pula '"'
        out := ""
        while (pos <= len) {
            ch := SubStr(text, pos, 1)
            pos += 1
            if (ch = '"')
                return out
            if (ch = "\") {
                if (pos > len)
                    throw ValueError("Escape incompleto em string JSON.")
                esc := SubStr(text, pos, 1)
                pos += 1
                switch esc {
                    case '"': out .= '"'
                    case "\": out .= "\"
                    case "/": out .= "/"
                    case "b": out .= Chr(8)
                    case "f": out .= Chr(12)
                    case "n": out .= "`n"
                    case "r": out .= "`r"
                    case "t": out .= "`t"
                    case "u":
                        hex := SubStr(text, pos, 4)
                        if (StrLen(hex) < 4 || !RegExMatch(hex, "^[0-9A-Fa-f]{4}$"))
                            throw ValueError("Escape unicode inválido na posição " pos ".")
                        out .= Chr(Integer("0x" hex))
                        pos += 4
                    default:
                        out .= esc
                }
            } else {
                out .= ch
            }
        }
        throw ValueError("String JSON não fechada.")
    }

    static _ParseNumber(text, &pos, len) {
        start := pos
        if (SubStr(text, pos, 1) = "-")
            pos += 1
        while (pos <= len && RegExMatch(SubStr(text, pos, 1), "[0-9]"))
            pos += 1
        isFloat := false
        if (pos <= len && SubStr(text, pos, 1) = ".") {
            isFloat := true
            pos += 1
            while (pos <= len && RegExMatch(SubStr(text, pos, 1), "[0-9]"))
                pos += 1
        }
        if (pos <= len && (SubStr(text, pos, 1) = "e" || SubStr(text, pos, 1) = "E")) {
            isFloat := true
            pos += 1
            if (pos <= len && (SubStr(text, pos, 1) = "+" || SubStr(text, pos, 1) = "-"))
                pos += 1
            while (pos <= len && RegExMatch(SubStr(text, pos, 1), "[0-9]"))
                pos += 1
        }
        numStr := SubStr(text, start, pos - start)
        return isFloat ? Float(numStr) : Integer(numStr)
    }

    static _Serialize(val, indent, depth) {
        if (val is String)
            return '"' Json._Escape(val) '"'
        if (val is Integer || val is Float)
            return String(val)
        if (val is Array) {
            if (val.Length = 0)
                return "[]"
            pad := indent > 0 ? Json._Repeat(" ", (depth + 1) * indent) : ""
            closePad := indent > 0 ? Json._Repeat(" ", depth * indent) : ""
            nl := indent > 0 ? "`n" : ""
            parts := ""
            for i, item in val {
                if (i > 1)
                    parts .= "," nl
                parts .= pad Json._Serialize(item, indent, depth + 1)
            }
            return "[" nl parts nl closePad "]"
        }
        if (val is Map) {
            if (val.Count = 0)
                return "{}"
            pad := indent > 0 ? Json._Repeat(" ", (depth + 1) * indent) : ""
            closePad := indent > 0 ? Json._Repeat(" ", depth * indent) : ""
            nl := indent > 0 ? "`n" : ""
            sep := indent > 0 ? ": " : ":"
            parts := ""
            first := true
            for k, v in val {
                if (!first)
                    parts .= "," nl
                first := false
                parts .= pad '"' Json._Escape(String(k)) '"' sep Json._Serialize(v, indent, depth + 1)
            }
            return "{" nl parts nl closePad "}"
        }
        if (val is Object) {
            pad := indent > 0 ? Json._Repeat(" ", (depth + 1) * indent) : ""
            closePad := indent > 0 ? Json._Repeat(" ", depth * indent) : ""
            nl := indent > 0 ? "`n" : ""
            sep := indent > 0 ? ": " : ":"
            parts := ""
            first := true
            for k, v in val.OwnProps() {
                if (!first)
                    parts .= "," nl
                first := false
                parts .= pad '"' Json._Escape(String(k)) '"' sep Json._Serialize(v, indent, depth + 1)
            }
            return first ? "{}" : "{" nl parts nl closePad "}"
        }
        return "null"
    }

    static _Escape(str) {
        str := StrReplace(str, "\", "\\")
        str := StrReplace(str, '"', '\"')
        str := StrReplace(str, "`b", "\b")
        str := StrReplace(str, "`f", "\f")
        str := StrReplace(str, "`n", "\n")
        str := StrReplace(str, "`r", "\r")
        str := StrReplace(str, "`t", "\t")
        return str
    }

    static _Repeat(ch, count) {
        out := ""
        loop count
            out .= ch
        return out
    }
}
