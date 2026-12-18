require_relative "../rest_base"

module ChefZero
  module Endpoints
    # ActorKeyEndpoint
    #
    # This class handles DELETE/GET/PUT requests for all client/user keys
    # **except** default public keys, i.e. requests with identity key
    # "default". Those are handled by ActorDefaultKeyEndpoint. See that class
    # for more information.
    #
    # /users/USER/keys/NAME
    # /organizations/ORG/clients/CLIENT/keys/NAME
    class ActorKeyEndpoint < RestBase
      DEFAULT_PUBLIC_KEY_NAME = "default".freeze

      def get(request)
        validate_actor!(request)
        key_path = data_path(request)
        already_json_response(200, get_data(request, key_path))
      end

      def delete(request)
        validate_actor!(request) # 404 if actor doesn't exist

        key_path = data_path(request)
        data = get_data(request, key_path)
        delete_data(request, key_path)

        already_json_response(200, data)
      end

      # Like Chef Infra Server, a PUT updates only the fields it names, and
      # `create_key: true` generates a new key pair. The response is the request
      # body without create_key, plus the new key pair if one was generated.
      # Changing the name renames the key and answers 201 with a Location.
      def put(request)
        actor_json = validate_actor!(request) # 404 if actor doesn't exist

        key_path = data_path(request)
        key_data = parse_json(get_data(request, key_path))
        request_body = parse_json(request.body)
        response_body = request_body.reject { |field, _| field == "create_key" }

        if request_body["create_key"]
          private_key, public_key = server.gen_key_pair
          response_body["private_key"] = private_key
          response_body["public_key"] = public_key
        end

        key_data.merge!(response_body.slice("name", "public_key", "expiration_date"))
        new_name = key_data["name"]

        if new_name == request.rest_path[-1]
          set_data(request, key_path, to_json(key_data))
          return json_response(200, response_body)
        end

        if new_name == DEFAULT_PUBLIC_KEY_NAME
          rename_to_default!(request, actor_json, key_data)
        else
          create_data(request, key_path[0..-2], new_name, to_json(key_data))
        end
        delete_data(request, key_path)

        uri = build_uri(request.base_uri, [ *request.rest_path[0..-2], new_name ])
        json_response(201, response_body, headers: { "Location" => uri })
      end

      private

      # The default key lives in the actor record, not under the keys path.
      def rename_to_default!(request, actor_json, key_data)
        actor_data = parse_json(actor_json)
        if actor_data["public_key"]
          raise RestErrorResponse.new(409, "Object already exists: #{build_uri(request.base_uri, [ *request.rest_path[0..-2], DEFAULT_PUBLIC_KEY_NAME ])}")
        end

        actor_data["public_key"] = key_data["public_key"]
        set_data(request, actor_path(request), to_json(actor_data))
      end

      def actor_path(request)
        request.rest_path[ client?(request) ? 0..3 : 0..1 ]
      end

      # Returns the keys data store path, which is the same as
      # `request.rest_path` except with "client_keys" instead of "clients" or
      # "user_keys" instead of "users."
      def data_path(request)
        request.rest_path.dup.tap do |path|
          if client?(request)
            path[2] = "client_keys"
          else
            path[0] = "user_keys"
          end
        end
      end

      # Raises RestErrorResponse (404) if actor doesn't exist
      def validate_actor!(request)
        get_data(request, actor_path(request))
      end

      def client?(request)
        request.rest_path[2] == "clients"
      end
    end
  end
end
