module ChefZero
  module Solr
    module Query
      class RangeQuery
        def initialize(from, to, from_inclusive, to_inclusive)
          @from = from
          @to = to
          @from_inclusive = from_inclusive
          @to_inclusive = to_inclusive
        end

        def to_s
          "#{@from_inclusive ? "[" : "{"}#{@from} TO #{@to}#{@to_inclusive ? "]" : "}"}"
        end

        def matches_values?(values)
          values.any? { |value| above_from?(value) && below_to?(value) }
        end

        def matches_doc?(doc)
          matches_values?(doc[DEFAULT_FIELD])
        end

        DEFAULT_FIELD = "text".freeze

        private

        def above_from?(value)
          return true if @from == "*"

          cmp = value <=> @from
          cmp == 1 || (cmp == 0 && @from_inclusive)
        end

        def below_to?(value)
          return true if @to == "*"

          cmp = value <=> @to
          cmp == -1 || (cmp == 0 && @to_inclusive)
        end
      end
    end
  end
end
