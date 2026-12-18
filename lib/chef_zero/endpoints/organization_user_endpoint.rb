require "ffi_yajl" unless defined?(FFI_Yajl)
require_relative "../rest_base"

module ChefZero
  module Endpoints
    # /organizations/ORG/users/NAME
    class OrganizationUserEndpoint < RestBase
      def get(request)
        username = request.rest_path[3]
        get_data(request) # 404 if user is not in org
        user = get_data(request, [ "users", username ])
        user = FFI_Yajl::Parser.parse(user)
        json_response(200, ChefData::DataNormalizer.normalize_user(user, username, ["username"], server.options[:osc_compat], "GET"))
      end

      def delete(request)
        orgname = request.rest_path[1]
        username = request.rest_path[3]
        get_data(request) # 404 if user is not in org

        # erchef will not remove an org admin; they have to leave the admins
        # group first.
        if group_member?(request, orgname, "admins", username)
          return json_response(403, { "error" => "Please remove #{username} from this organization's admins group before removing him or her from the organization." })
        end

        delete_data(request)
        remove_from_group(request, orgname, "users", username)

        user = FFI_Yajl::Parser.parse(get_data(request, [ "users", username ]))
        json_response(200, ChefData::DataNormalizer.normalize_user(user, username, ["username"], server.options[:osc_compat], "GET"))
      end

      # Note: post to a named org user is not permitted, alllow invalid method handling (405)

      private

      def group(request, orgname, groupname)
        json = get_data(request, [ "organizations", orgname, "groups", groupname ], :nil)
        return nil unless json

        ChefData::DataNormalizer.normalize_group(FFI_Yajl::Parser.parse(json), groupname, orgname)
      end

      def group_member?(request, orgname, groupname, username)
        g = group(request, orgname, groupname)
        !!g && g["users"].include?(username)
      end

      def remove_from_group(request, orgname, groupname, username)
        g = group(request, orgname, groupname)
        return unless g && (g["users"].include?(username) || g["actors"].include?(username))

        g["users"].delete(username)
        g["actors"].delete(username)
        set_data(request, [ "organizations", orgname, "groups", groupname ], FFI_Yajl::Encoder.encode(g, pretty: true))
      end
    end
  end
end
