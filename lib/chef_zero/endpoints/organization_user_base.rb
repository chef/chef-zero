require "ffi_yajl" unless defined?(FFI_Yajl)
require_relative "../rest_base"

module ChefZero
  module Endpoints
    module OrganizationUserBase

      def self.get(obj, request, &block)
        result = obj.list_data(request).map(&block)
        obj.json_response(200, result)
      end

      # The invitation record erchef returns when an invitation is rescinded,
      # accepted or rejected (oc_chef_org_user_invite:to_ejson/1).
      def self.invitation(id, orgname, username)
        {
          "id" => id,
          "orgname" => orgname,
          "username" => username,
          "organization" => { "deprecated" => true, "name" => orgname },
          "user" => "deprecated",
          "organization_admin_actor_id" => "deprecated",
        }
      end

    end
  end
end
