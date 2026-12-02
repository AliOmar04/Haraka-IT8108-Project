import Foundation

enum ProductBarcodeLookup {
    enum LookupError: Error {
        case invalidBarcode
        case unavailable
        case incompleteNutrition
    }

    static func food(for rawCode: String) async throws -> NutritionFood? {
        let code = rawCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard [8, 12, 13, 14].contains(code.count),
              code.utf8.allSatisfy({ (48...57).contains($0) }) else {
            throw LookupError.invalidBarcode
        }

        if let food = NutritionFood.matching(barcode: code) { return food }

        var endpoint = URLComponents()
        endpoint.scheme = "https"
        endpoint.host = "world.openfoodfacts.org"
        endpoint.path = "/api/v2/product/\(code).json"
        endpoint.queryItems = [.init(name: "fields", value: "product_name,product_name_en,nutriments,nutrition_data_per")]
        guard let url = endpoint.url else { throw LookupError.unavailable }

        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("Haraka/1.0 (https://github.com/AliOmar04/Haraka-IT8108-Project)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw LookupError.unavailable }
        if http.statusCode == 404 { return nil }
        guard http.statusCode == 200 else { throw LookupError.unavailable }

        let result = try JSONDecoder().decode(Response.self, from: data)
        guard let product = result.product else { return nil }
        let names = [product.product_name_en, product.product_name].compactMap {
            $0?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let name = names.first(where: { !$0.isEmpty }),
              let nutrients = product.nutriments,
              let calories = nutrients["energy-kcal_100g"],
              let protein = nutrients["proteins_100g"],
              let carbs = nutrients["carbohydrates_100g"],
              let fat = nutrients["fat_100g"],
              [calories, protein, carbs, fat].allSatisfy({ $0.isFinite && $0 >= 0 }) else {
            throw LookupError.incompleteNutrition
        }

        return NutritionFood(
            id: "off-" + String(code.drop(while: { $0 == "0" })),
            name: name, portion: product.nutrition_data_per == "100ml" ? "100 mL" : "100 g",
            values: .init(calories: calories, protein: protein, carbs: carbs, fat: fat), barcode: code
        )
    }

    private struct Response: Decodable {
        let product: Product?
    }

    private struct Product: Decodable {
        let product_name: String?
        let product_name_en: String?
        let nutrition_data_per: String?
        let nutriments: [String: Double]?

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            product_name = try container.decodeIfPresent(String.self, forKey: .product_name)
            product_name_en = try container.decodeIfPresent(String.self, forKey: .product_name_en)
            nutrition_data_per = try container.decodeIfPresent(String.self, forKey: .nutrition_data_per)
            let fields = try container.decodeIfPresent(Nutriments.self, forKey: .nutriments)
            nutriments = fields?.values
        }

        private enum CodingKeys: String, CodingKey {
            case product_name, product_name_en, nutrition_data_per, nutriments
        }
    }

    private struct Nutriments: Decodable {
        let values: [String: Double]

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: Field.self)
            var numbers: [String: Double] = [:]
            for field in container.allKeys {
                if let number = try? container.decode(Double.self, forKey: field) {
                    numbers[field.stringValue] = number
                } else if let string = try? container.decode(String.self, forKey: field) {
                    numbers[field.stringValue] = Double(string)
                }
            }
            values = numbers
        }

        private struct Field: CodingKey {
            let stringValue: String
            var intValue: Int? { nil }
            init(stringValue: String) { self.stringValue = stringValue }
            init?(intValue: Int) { return nil }
        }
    }
}
