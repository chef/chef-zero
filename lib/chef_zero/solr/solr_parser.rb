require_relative "query/binary_operator"
require_relative "query/unary_operator"
require_relative "query/term"
require_relative "query/phrase"
require_relative "query/range_query"
require_relative "query/subquery"
require_relative "query/boolean_query"

module ChefZero
  module Solr
    class ParseError < RuntimeError; end

    class SolrParser
      def initialize(query_string)
        @query_string = query_string
        @index = 0
      end

      def parse
        read_expression
      end

      #
      # Tokenization
      #
      def peek_token
        @next_token ||= parse_token
      end

      def next_token
        result = peek_token
        @next_token = nil
        result
      end

      def parse_token
        # Skip whitespace
        skip_whitespace
        return nil if eof?

        # Operators
        operator = peek_operator_token
        if operator
          @index += operator.length
          operator
        else
          # Everything that isn't whitespace or an operator, is part of a term
          # (characters plus backslashed escaped characters)
          start_index = @index
          loop do
            if @query_string[@index] == "\\"
              @index += 1
            end
            @index += 1 unless eof?
            break if eof? || !peek_term_token
          end
          @query_string[start_index..@index - 1]
        end
      end

      def skip_whitespace
        if @query_string[@index] =~ /\s/
          whitespace = /\s+/.match(@query_string, @index) || peek
          @index += whitespace[0].length
        end
      end

      def peek_term_token
        return nil if @query_string[@index] =~ /\s/

        op = peek_operator_token
        !op || op == "-"
      end

      def peek_operator_token
        if ['"', "+", "-", "!", "(", ")", "{", "}", "[", "]", "^", ":"].include?(@query_string[@index])
          return @query_string[@index]
        else
          result = @query_string[@index..@index + 1]
          if ["&&", "||"].include?(result)
            return result
          end
        end

        nil
      end

      def eof?
        !@next_token && @index >= @query_string.length
      end

      # Parse tree creation
      #
      # An expression is a list of clauses, combined the way Lucene's classic
      # query parser (and so erchef's search backend) combines them, with OR as
      # the default operator:
      #
      # - a clause with no operator or modifier is optional
      # - AND makes the clauses on both sides of it required, unless the one
      #   before it is prohibited
      # - NOT, ! and - make the clause after them prohibited, whatever
      #   operator comes before them, and + makes it required
      #
      # So "a NOT b" is "a AND NOT b", and "a AND b OR c" is "a AND b".
      def read_expression
        clauses = []
        # Expression is over when we hit a close paren or eof
        # (peek_token has the side effect of skipping whitespace for us, so we
        # really know if we're at eof or not)
        until peek_token == ")" || eof?
          conjunction = nil
          if !clauses.empty? && conjunction?(peek_token)
            conjunction = CONJUNCTIONS[next_token]
          end
          modifier = read_modifier
          add_clause(clauses, conjunction, modifier, read_clause)
        end
        parse_error(nil, "Expected expression!") if clauses.empty?

        if clauses.size == 1 && clauses.first.first == :should
          clauses.first.last
        else
          Query::BooleanQuery.new(clauses)
        end
      end

      def read_modifier
        if peek_token == "+"
          next_token
          :must
        elsif ["-", "!", "NOT"].include?(peek_token)
          next_token
          :must_not
        end
      end

      def read_clause
        clause = read_single_expression
        # Boosts change relevance, not which documents match.
        while peek_token == "^"
          next_token
          boost = next_token
          parse_error(boost, "Expected boost value") unless boost
        end
        clause
      end

      def add_clause(clauses, conjunction, modifier, query)
        if conjunction == "AND" && clauses.last.first != :must_not
          clauses.last[0] = :must
        end

        occur =
          if modifier == :must_not
            :must_not
          elsif modifier == :must || conjunction == "AND"
            :must
          else
            :should
          end
        clauses << [occur, query]
      end

      CONJUNCTIONS = { "AND" => "AND", "&&" => "AND", "OR" => "OR", "||" => "OR" }.freeze

      def conjunction?(token)
        CONJUNCTIONS.key?(token)
      end

      def parse_error(token, str)
        raise ChefZero::Solr::ParseError, "Error on token '#{token}' at #{@index} of '#{@query_string}': #{str}"
      end

      def read_single_expression
        token = next_token
        # If EOF, we have a problem Houston
        if !token
          parse_error(nil, "Expected expression!")

        # If it's an unary operand, build that
        elsif unary_operator?(token)
          operand = read_single_expression
          # TODO We rely on all unary operators having higher precedence than all
          # binary operators.  Check if this is the case.
          Query::UnaryOperator.new(token, operand)

        # If it's the start of a phrase, read the terms in the phrase
        elsif token == '"'
          # Read terms until close "
          phrase_terms = []
          until (term = next_token) == '"'
            phrase_terms << Query::Term.new(term)
          end
          Query::Phrase.new(phrase_terms)

        # If it's the start of a range query, build that
        elsif token == "{" || token == "["
          left = next_token
          parse_error(left, "Expected left term in range query") unless left
          to = next_token
          parse_error(left, "Expected TO in range query") if to != "TO"
          right = next_token
          parse_error(right, "Expected left term in range query") unless right
          end_range = next_token
          parse_error(right, "Expected end range '#{end_range}") unless ["}", "]"].include?(end_range)
          Query::RangeQuery.new(left, right, token == "[", end_range == "]")

        elsif token == "("
          subquery = read_expression
          close_paren = next_token
          parse_error(close_paren, "Expected ')'") if close_paren != ")"
          Query::Subquery.new(subquery)

        # If it's the end of a closure, raise an exception
        elsif ["}", "]", ")"].include?(token)
          parse_error(token, "Unexpected end paren")

        # If it's a binary operator, raise an exception
        elsif binary_operator?(token)
          parse_error(token, "Unexpected binary operator")

        # Otherwise it's a term.
        else
          term = Query::Term.new(token)
          if peek_token == ":"
            Query::BinaryOperator.new(term, next_token, read_single_expression)
          else
            term
          end
        end
      end

      def unary_operator?(token)
        [ "NOT", "+", "-", "!" ].include?(token)
      end

      def binary_operator?(token)
        conjunction?(token) || ["^", ":"].include?(token)
      end

      DEFAULT_FIELD = "text".freeze
    end
  end
end
