require "ffi_yajl" unless defined?(FFI_Yajl)
require_relative "../rest_base"
require_relative "organization_user_base"

module ChefZero
  module Endpoints
    # /organizations/ORG/association_requests/ID
    class OrganizationAssociationRequestEndpoint < RestBase
      def delete(request)
        orgname = request.rest_path[1]
        id = request.rest_path[3]
        if id !~ /(.+)-#{orgname}$/
          raise HttpErrorResponse.new(404, "Invalid ID #{id}.  Must be of the form username-#{orgname}")
        end

        username = $1
        path = request.rest_path[0..-2] + [username]
        delete_data(request, path)
        json_response(200, OrganizationUserBase.invitation(id, orgname, username))
      end
    end
  end
end
