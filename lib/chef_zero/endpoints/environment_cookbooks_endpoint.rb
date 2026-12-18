require "ffi_yajl" unless defined?(FFI_Yajl)
require_relative "cookbooks_base"

module ChefZero
  module Endpoints
    # /environments/NAME/cookbooks
    class EnvironmentCookbooksEndpoint < CookbooksBase
      def get(request)
        environment = FFI_Yajl::Parser.parse(get_data(request, request.rest_path[0..3]))
        constraints = environment["cookbook_versions"] || {}
        if request.query_params["num_versions"] == "all"
          num_versions = nil
        elsif request.query_params["num_versions"]
          num_versions = request.query_params["num_versions"].to_i
        else
          num_versions = 1
        end
        cookbooks = all_cookbooks_list(request)

        # Like the Chef Infra Server, leave out cookbooks that have no version
        # the environment allows, unless that is every cookbook; then list
        # them all with no versions.
        allowed = []
        filter_cookbooks(cookbooks, constraints) { |name, versions| allowed << name unless versions.empty? }
        cookbooks = cookbooks.slice(*allowed) unless allowed.empty?

        json_response(200, format_cookbooks_list(request, cookbooks, constraints, num_versions))
      end
    end
  end
end
