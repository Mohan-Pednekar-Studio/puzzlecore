package com.mohanpednekar.puzzlemechanics.jigsaw;

import java.nio.ByteBuffer;
import java.nio.charset.CharacterCodingException;
import java.nio.charset.CharsetDecoder;
import java.nio.charset.CodingErrorAction;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Bounded, strict UTF-8 JSON reader/writer for picture-jigsaw wire v1 responses.
 * Rejects invalid UTF-8, duplicate object keys, trailing tokens, floats, exponents,
 * leading zeros, negative zero, integer overflow, and excessive nesting/size.
 * Has no Android or third-party dependencies so host and Android share identical parsing.
 */
public final class JigsawJson {
    public static final int MAX_DEPTH = 8;
    public static final int MAX_OBJECT_KEYS = 32;
    public static final int MAX_ARRAY_ITEMS = 256;

    private final String text;
    private final int maximumArrayItems;
    private int index;

    private JigsawJson(String text, int maximumArrayItems) {
        this.text = text;
        this.maximumArrayItems = maximumArrayItems;
        this.index = 0;
    }

    public static Object parse(byte[] utf8, int maxBytes) {
        return parse(utf8, maxBytes, MAX_ARRAY_ITEMS);
    }

    /** Explicit separate wire bound; original picture-jigsaw callers retain 256. */
    public static Object parse(byte[] utf8, int maxBytes, int maximumArrayItems) {
        if (maximumArrayItems < 1 || maximumArrayItems > 4096) {
            throw new IllegalArgumentException("JSON array limit out of bounds");
        }
        if (utf8 == null) {
            throw new IllegalArgumentException("JSON response is null");
        }
        if (utf8.length == 0 || utf8.length > maxBytes) {
            throw new IllegalArgumentException("JSON response byte length out of bounds: " + utf8.length);
        }
        final String decoded;
        try {
            CharsetDecoder decoder = StandardCharsets.UTF_8.newDecoder()
                    .onMalformedInput(CodingErrorAction.REPORT)
                    .onUnmappableCharacter(CodingErrorAction.REPORT);
            decoded = decoder.decode(ByteBuffer.wrap(utf8)).toString();
        } catch (CharacterCodingException e) {
            throw new IllegalArgumentException("Invalid UTF-8 in JSON response", e);
        }
        JigsawJson parser = new JigsawJson(decoded, maximumArrayItems);
        Object value = parser.readValue(0);
        parser.skipWhitespace();
        if (parser.index != parser.text.length()) {
            throw new IllegalArgumentException("Trailing content at index " + parser.index);
        }
        return value;
    }

    private void skipWhitespace() {
        while (index < text.length()) {
            char c = text.charAt(index);
            if (c == ' ' || c == '\t' || c == '\r' || c == '\n') {
                index++;
            } else {
                break;
            }
        }
    }

    private Object readValue(int depth) {
        if (depth > MAX_DEPTH) {
            throw new IllegalArgumentException("JSON nesting exceeds maximum depth");
        }
        skipWhitespace();
        if (index >= text.length()) {
            throw new IllegalArgumentException("Unexpected end of JSON input");
        }
        char c = text.charAt(index);
        if (c == '{') {
            return readObject(depth + 1);
        }
        if (c == '[') {
            return readArray(depth + 1);
        }
        if (c == '"') {
            return readString();
        }
        if (c == 't') {
            expectLiteral("true");
            return Boolean.TRUE;
        }
        if (c == 'f') {
            expectLiteral("false");
            return Boolean.FALSE;
        }
        if (c == 'n') {
            expectLiteral("null");
            return null;
        }
        if (c == '-' || (c >= '0' && c <= '9')) {
            return readInt();
        }
        throw new IllegalArgumentException("Unexpected character '" + c + "' at index " + index);
    }

    private Map<String, Object> readObject(int nextDepth) {
        index++; // '{'
        Map<String, Object> map = new LinkedHashMap<String, Object>();
        skipWhitespace();
        if (consume('}')) {
            return Collections.unmodifiableMap(map);
        }
        while (true) {
            if (map.size() >= MAX_OBJECT_KEYS) {
                throw new IllegalArgumentException("JSON object exceeds maximum key count");
            }
            skipWhitespace();
            if (index >= text.length() || text.charAt(index) != '"') {
                throw new IllegalArgumentException("Expected object key string at index " + index);
            }
            String key = readString();
            if (map.containsKey(key)) {
                throw new IllegalArgumentException("Duplicate JSON object key: " + key);
            }
            skipWhitespace();
            if (!consume(':')) {
                throw new IllegalArgumentException("Expected ':' after key at index " + index);
            }
            Object value = readValue(nextDepth);
            map.put(key, value);
            skipWhitespace();
            if (consume('}')) {
                return Collections.unmodifiableMap(map);
            }
            if (!consume(',')) {
                throw new IllegalArgumentException("Expected ',' or '}' at index " + index);
            }
        }
    }

    private List<Object> readArray(int nextDepth) {
        index++; // '['
        List<Object> list = new ArrayList<Object>();
        skipWhitespace();
        if (consume(']')) {
            return Collections.unmodifiableList(list);
        }
        while (true) {
            if (list.size() >= maximumArrayItems) {
                throw new IllegalArgumentException("JSON array exceeds maximum item count");
            }
            list.add(readValue(nextDepth));
            skipWhitespace();
            if (consume(']')) {
                return Collections.unmodifiableList(list);
            }
            if (!consume(',')) {
                throw new IllegalArgumentException("Expected ',' or ']' at index " + index);
            }
        }
    }

    private String readString() {
        index++; // '"'
        StringBuilder sb = new StringBuilder();
        while (index < text.length()) {
            char c = text.charAt(index++);
            if (c == '"') {
                return sb.toString();
            }
            if (c < 0x20) {
                throw new IllegalArgumentException("Unescaped control character in JSON string");
            }
            if (c == '\\') {
                if (index >= text.length()) {
                    throw new IllegalArgumentException("Unterminated JSON escape");
                }
                char esc = text.charAt(index++);
                switch (esc) {
                    case '"': sb.append('"'); break;
                    case '\\': sb.append('\\'); break;
                    case '/': sb.append('/'); break;
                    case 'b': sb.append('\b'); break;
                    case 'f': sb.append('\f'); break;
                    case 'n': sb.append('\n'); break;
                    case 'r': sb.append('\r'); break;
                    case 't': sb.append('\t'); break;
                    case 'u':
                        if (index + 4 > text.length()) {
                            throw new IllegalArgumentException("Truncated \\u escape in JSON string");
                        }
                        int code = 0;
                        for (int k = 0; k < 4; k++) {
                            int digit = hexDigit(text.charAt(index++));
                            if (digit < 0) {
                                throw new IllegalArgumentException("Invalid hex digit in \\u escape");
                            }
                            code = (code << 4) | digit;
                        }
                        sb.append((char) code);
                        break;
                    default:
                        throw new IllegalArgumentException("Invalid JSON escape: \\" + esc);
                }
            } else {
                sb.append(c);
            }
        }
        throw new IllegalArgumentException("Unterminated JSON string");
    }

    private Integer readInt() {
        int start = index;
        boolean negative = false;
        if (text.charAt(index) == '-') {
            negative = true;
            index++;
            if (index >= text.length()) {
                throw new IllegalArgumentException("Incomplete negative number");
            }
        }
        char first = text.charAt(index);
        if (first < '0' || first > '9') {
            throw new IllegalArgumentException("Invalid number at index " + start);
        }
        if (first == '0') {
            index++;
            if (negative) {
                throw new IllegalArgumentException("Negative zero is not allowed");
            }
            if (index < text.length()) {
                char next = text.charAt(index);
                if (next >= '0' && next <= '9') {
                    throw new IllegalArgumentException("Leading zeros are not allowed");
                }
            }
        } else {
            index++;
            while (index < text.length()) {
                char d = text.charAt(index);
                if (d >= '0' && d <= '9') {
                    index++;
                } else {
                    break;
                }
            }
        }
        if (index < text.length()) {
            char after = text.charAt(index);
            if (after == '.' || after == 'e' || after == 'E') {
                throw new IllegalArgumentException("Non-integer JSON number is not allowed");
            }
        }
        String token = text.substring(start, index);
        if (token.length() > 11) {
            throw new IllegalArgumentException("JSON integer out of 32-bit range: " + token);
        }
        try {
            return Integer.valueOf(Integer.parseInt(token));
        } catch (NumberFormatException e) {
            throw new IllegalArgumentException("JSON integer out of 32-bit range: " + token, e);
        }
    }

    private void expectLiteral(String literal) {
        if (!text.startsWith(literal, index)) {
            throw new IllegalArgumentException("Expected literal '" + literal + "' at index " + index);
        }
        index += literal.length();
    }

    private boolean consume(char expected) {
        if (index < text.length() && text.charAt(index) == expected) {
            index++;
            return true;
        }
        return false;
    }

    private static int hexDigit(char c) {
        if (c >= '0' && c <= '9') return c - '0';
        if (c >= 'a' && c <= 'f') return 10 + (c - 'a');
        if (c >= 'A' && c <= 'F') return 10 + (c - 'A');
        return -1;
    }

    public static String quoteString(String value) {
        if (value == null) {
            throw new IllegalArgumentException("Cannot quote null string");
        }
        StringBuilder sb = new StringBuilder(value.length() + 2);
        sb.append('"');
        for (int i = 0; i < value.length(); i++) {
            char c = value.charAt(i);
            switch (c) {
                case '"': sb.append("\\\""); break;
                case '\\': sb.append("\\\\"); break;
                case '\b': sb.append("\\b"); break;
                case '\f': sb.append("\\f"); break;
                case '\n': sb.append("\\n"); break;
                case '\r': sb.append("\\r"); break;
                case '\t': sb.append("\\t"); break;
                default:
                    if (c < 0x20) {
                        sb.append(String.format("\\u%04x", (int) c));
                    } else {
                        sb.append(c);
                    }
            }
        }
        sb.append('"');
        return sb.toString();
    }

    @SuppressWarnings("unchecked")
    static Map<String, Object> asObject(Object value, String name) {
        if (!(value instanceof Map)) {
            throw new IllegalArgumentException("Expected JSON object for " + name);
        }
        return (Map<String, Object>) value;
    }

    @SuppressWarnings("unchecked")
    static List<Object> asArray(Object value, String name) {
        if (!(value instanceof List)) {
            throw new IllegalArgumentException("Expected JSON array for " + name);
        }
        return (List<Object>) value;
    }

    static String requireString(Map<String, Object> obj, String key) {
        if (!obj.containsKey(key) || !(obj.get(key) instanceof String)) {
            throw new IllegalArgumentException("Missing or non-string field: " + key);
        }
        return (String) obj.get(key);
    }

    static int requireInt(Map<String, Object> obj, String key) {
        if (!obj.containsKey(key) || !(obj.get(key) instanceof Integer)) {
            throw new IllegalArgumentException("Missing or non-integer field: " + key);
        }
        return ((Integer) obj.get(key)).intValue();
    }

    static Integer requireNullableInt(Map<String, Object> obj, String key) {
        if (!obj.containsKey(key)) {
            throw new IllegalArgumentException("Missing field: " + key);
        }
        Object v = obj.get(key);
        if (v == null) {
            return null;
        }
        if (!(v instanceof Integer)) {
            throw new IllegalArgumentException("Expected integer or null for field: " + key);
        }
        return (Integer) v;
    }

    static boolean requireBoolean(Map<String, Object> obj, String key) {
        if (!obj.containsKey(key) || !(obj.get(key) instanceof Boolean)) {
            throw new IllegalArgumentException("Missing or non-boolean field: " + key);
        }
        return ((Boolean) obj.get(key)).booleanValue();
    }

    static Map<String, Object> requireObject(Map<String, Object> obj, String key) {
        if (!obj.containsKey(key)) {
            throw new IllegalArgumentException("Missing field: " + key);
        }
        return asObject(obj.get(key), key);
    }

    static Map<String, Object> requireNullableObject(Map<String, Object> obj, String key) {
        if (!obj.containsKey(key)) {
            throw new IllegalArgumentException("Missing field: " + key);
        }
        Object v = obj.get(key);
        if (v == null) {
            return null;
        }
        return asObject(v, key);
    }

    static List<Object> requireArray(Map<String, Object> obj, String key) {
        if (!obj.containsKey(key)) {
            throw new IllegalArgumentException("Missing field: " + key);
        }
        return asArray(obj.get(key), key);
    }
}
