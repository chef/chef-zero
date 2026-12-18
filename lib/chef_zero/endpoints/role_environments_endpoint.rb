require "ffi_yajl" unless defined?(FFI_Yajl)
require_relative "../rest_base"
require_relative "../chef_data/data_normalizer"

module ChefZero
  module Endpoints
    # /roles/NAME/environments
    class RoleEnvironmentsEndpoint < RestBase
      def get(request)
        role = FFI_Yajl::Parser.parse(get_data(request, request.rest_path[0..3]))
        role = ChefData::DataNormalizer.normalize_role(role, request.rest_path[3])
        json_response(200, [ "_default" ] + role["env_run_lists"].keys)
      end
    end
  end
end
