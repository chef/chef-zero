require "ffi_yajl" unless defined?(FFI_Yajl)
require_relative "rest_object_endpoint"
require_relative "data_bag_item_endpoint"
require_relative "../chef_data/data_normalizer"

module ChefZero
  module Endpoints
    # /data/NAME/NAME
    class DataBagItemEndpoint < RestObjectEndpoint
      def initialize(server)
        super(server, "id")
      end

      def put(request)
        # Data bag items cannot be renamed
        return error(400, "DataBagItem name mismatch.") if is_rename?(request)

        super(request)
      end

      def populate_defaults(request, response_json)
        DataBagItemEndpoint.populate_defaults(request, response_json, request.rest_path[3], request.rest_path[4])
      end

      def self.populate_defaults(request, response_json, data_bag, data_bag_item)
        response = FFI_Yajl::Parser.parse(response_json)
        response = ChefData::DataNormalizer.normalize_data_bag_item(response, data_bag, data_bag_item, request.method)
        FFI_Yajl::Encoder.encode(response, pretty: true)
      end

      private

      # The id of a wrapped item is inside raw_data
      def identity_key_value(request)
        request_json = parse_json(request.body)
        if request_json["json_class"] == "Chef::DataBagItem" && request_json["raw_data"]
          request_json = request_json["raw_data"]
        end
        request_json["id"]
      end
    end
  end
end
