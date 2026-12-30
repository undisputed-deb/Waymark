import CoreLocation

/// Google encoded polyline, latitude first. Bad input yields the points decoded so far.
enum Polyline {
    static func decode(_ text: String, precision: Int) -> [CLLocationCoordinate2D] {
        let scale = pow(10, Double(min(max(precision, 0), 10)))
        var bytes = text.utf8.makeIterator()
        var result: [CLLocationCoordinate2D] = []
        var lat = 0
        var lon = 0

        func next() -> Int? {
            var value = 0
            var shift = 0
            while let byte = bytes.next(), byte >= 63, shift < 55 {
                let chunk = Int(byte) - 63
                value |= (chunk & 0x1F) << shift
                shift += 5
                if chunk < 0x20 { return value & 1 == 1 ? ~(value >> 1) : value >> 1 }
            }
            return nil
        }

        while let deltaLat = next(), let deltaLon = next() {
            lat &+= deltaLat
            lon &+= deltaLon
            let point = CLLocationCoordinate2D(latitude: Double(lat) / scale, longitude: Double(lon) / scale)
            guard CLLocationCoordinate2DIsValid(point) else { break }
            result.append(point)
        }
        return result
    }

    static func encode(_ points: [CLLocationCoordinate2D], precision: Int = 6) -> String {
        let scale = pow(10, Double(precision))
        var out = ""
        var previous = (0, 0)
        func append(_ delta: Int) {
            var value = delta < 0 ? ~(delta << 1) : delta << 1
            while value >= 0x20 {
                out.append(Character(UnicodeScalar(UInt8((0x20 | (value & 0x1F)) + 63))))
                value >>= 5
            }
            out.append(Character(UnicodeScalar(UInt8(value + 63))))
        }
        for point in points {
            let current = (Int((point.latitude * scale).rounded()), Int((point.longitude * scale).rounded()))
            append(current.0 - previous.0)
            append(current.1 - previous.1)
            previous = current
        }
        return out
    }
}
