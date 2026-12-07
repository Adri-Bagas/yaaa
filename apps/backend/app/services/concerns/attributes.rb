module Concerns
  # Shared parsing for service attributes coming from JSON or form params.
  module Attributes
    private

    def fetch_attr(attributes, key)
      attributes.key?(key) ? attributes[key] : attributes[key.to_sym]
    end

    def attr_present?(attributes, key)
      attributes.key?(key) || attributes.key?(key.to_sym)
    end

    def attr_str(attributes, key)
      fetch_attr(attributes, key).to_s.strip
    end

    def parse_integer_id(value)
      return nil if value.nil? || value == true || value == false
      return value if value.is_a?(Integer)
      return nil unless value.is_a?(String) && value.strip.match?(/\A\d+\z/)

      value.strip.to_i
    end
  end
end
