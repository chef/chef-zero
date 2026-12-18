require "ffi_yajl" unless defined?(FFI_Yajl)
require_relative "../rest_base"
require_relative "../chef_data/data_normalizer"
require_relative "../chef_data/acl_path"

module ChefZero
  module Endpoints
    # /organizations/ORG/THING/NAME/_acl
    # Where THING is:
    # - clients, data, containers, cookbooks, environments
    #   groups, roles, nodes, users
    # or
    # /organizations/ORG/organization/_acl
    # /users/NAME/_acl
    class AclsEndpoint < RestBase
      def get(request)
        path = request.rest_path[0..-2] # Strip off _acl
        path = path[0..1] if path.size == 3 && path[0] == "organizations" && %w{organization organizations}.include?(path[2])
        acl_path = ChefData::AclPath.get_acl_data_path(path)
        unless acl_path
          raise RestErrorResponse.new(404, "Object not found: #{build_uri(request.base_uri, request.rest_path)}")
        end

        acls = FFI_Yajl::Parser.parse(get_data(request, acl_path))
        acls = ChefData::DataNormalizer.normalize_acls(acls)
        if request.query_params["detail"] == "granular"
          acls.each do |perm, ace|
            # An ACE written with a flat "actors" list has no users/clients
            # split stored, so work it out from who the actors are.
            unless ace.key?("users")
              ace["users"], ace["clients"] = split_actors(request, ace["actors"])
            end
            ace["actors"] = []
          end
        else
          acls.each do |perm, ace|
            acls[perm].delete("clients")
            acls[perm].delete("users")
          end
        end

        json_response(200, acls)
      end

      private

      # Split an ACE's actors into [users, clients]. Org ACLs can name
      # clients; any other name is a user, as are all actors of a global
      # (/users/NAME) ACL.
      def split_actors(request, actors)
        return [ actors, [] ] unless request.rest_path[0] == "organizations"

        clients, users = actors.partition do |name|
          exists_data?(request, [ "organizations", request.rest_path[1], "clients", name ])
        end
        [ users, clients ]
      end
    end
  end
end
