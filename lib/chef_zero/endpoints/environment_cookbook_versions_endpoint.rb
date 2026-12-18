require "ffi_yajl" unless defined?(FFI_Yajl)
require_relative "../rest_base"
require_relative "../rest_error_response"

module ChefZero
  module Endpoints
    # /environments/NAME/cookbook_versions
    class EnvironmentCookbookVersionsEndpoint < RestBase

      def post(request)
        cookbook_names = list_data(request, request.rest_path[0..1] + ["cookbooks"])

        # Get the list of cookbooks and versions desired by the runlist
        run_list = FFI_Yajl::Parser.parse(request.body)["run_list"]
        run_list_items = run_list.map do |run_list_entry|
          if run_list_entry =~ /(.+)::.+\@(.+)/ || run_list_entry =~ /(.+)\@(.+)/
            [ $1, $2 ]
          else
            [ run_list_entry.split("::")[0], nil ]
          end
        end

        missing = run_list_items.map(&:first).uniq.reject { |name| cookbook_names.include?(name) }
        raise RestErrorResponse.new(412, no_such_cookbooks_error(missing)) unless missing.empty?

        # Filter by environment constraints
        environment = FFI_Yajl::Parser.parse(get_data(request, request.rest_path[0..3]))
        environment_constraints = environment["cookbook_versions"] || {}

        desired_versions = {}
        run_list_items.each do |name, version|
          versions = list_data(request, request.rest_path[0..1] + ["cookbooks", name])
          desired_versions[name] = version ? versions & [ version ] : versions
        end
        desired_versions.each_key do |name|
          desired_versions = filter_by_constraint(desired_versions, name, environment_constraints[name])
        end

        no_versions = run_list_items.select { |name, _| desired_versions[name].empty? }
        unless no_versions.empty?
          raise RestErrorResponse.new(412, no_versions_error(no_versions.map { |item| run_list_constraint(*item) }.uniq))
        end

        # Depsolve!
        solved, cookbook_obj_cache = depsolve(request, desired_versions.keys, desired_versions, environment_constraints)
        raise RestErrorResponse.new(412, unsolvable_error(request, run_list_items, desired_versions, environment_constraints, cookbook_names)) unless solved

        result = {}
        solved.each_pair do |name, versions|
          if cookbook_obj_cache.dig(name, versions[0])
            cookbook = cookbook_obj_cache[name][versions[0]]
          else
            cookbook = FFI_Yajl::Parser.parse(get_data(request, request.rest_path[0..1] + ["cookbooks", name, versions[0]]))
          end
          result[name] = ChefData::DataNormalizer.normalize_cookbook(self, request.rest_path[0..1], cookbook, name, versions[0], request.base_uri, "MIN", false, api_version: request.api_version)
        end
        json_response(200, result)
      end

      def depsolve(request, unsolved, desired_versions, environment_constraints, cookbook_obj_cache = nil)
        desired_versions.each do |cb, ver|
          if ver.empty?
            @last_constraint_failure = cb
            return [nil, nil]
          end
        end

        # If everything is already
        solve_for = unsolved[0]
        return [desired_versions, cookbook_obj_cache] unless solve_for

        # Cache the get_data calls - this saves the need to run the get_data call a second time in #post
        # Conceptually: cache[cookbook][version] = cookbook_object
        cookbook_obj_cache ||= {}

        # Go through each desired version of this cookbook, starting with the latest,
        # until we find one we can solve successfully with
        sort_versions(desired_versions[solve_for]).each do |desired_version|
          new_desired_versions = desired_versions.clone
          new_desired_versions[solve_for] = [ desired_version ]
          new_unsolved = unsolved[1..-1]

          # Pick this cookbook, and add dependencies
          cookbook_obj = cookbook_obj_cache.dig(solve_for, desired_version) ||
            FFI_Yajl::Parser.parse(get_data(request, request.rest_path[0..1] + ["cookbooks", solve_for, desired_version]))
          cookbook_obj_cache[solve_for] ||= {}
          cookbook_obj_cache[solve_for][desired_version] = cookbook_obj
          cookbook_metadata = cookbook_obj["metadata"] || {}
          cookbook_dependencies = cookbook_metadata["dependencies"] || {}
          dep_not_found = false
          cookbook_dependencies.each_pair do |dep_name, dep_constraint|
            # If the dep is not already in the list, add it to the list to solve
            # and bring in all environment-allowed cookbook versions to desired_versions
            unless new_desired_versions.key?(dep_name)
              new_unsolved += [dep_name]
              # If the dep is missing, we will try other versions of the cookbook that might not have the bad dep.
              unless exists_data_dir?(request, request.rest_path[0..1] + ["cookbooks", dep_name])
                @last_missing_dep = dep_name.to_s
                dep_not_found = true
                break
              end
              new_desired_versions[dep_name] = list_data(request, request.rest_path[0..1] + ["cookbooks", dep_name])
              new_desired_versions = filter_by_constraint(new_desired_versions, dep_name, environment_constraints[dep_name])
            end
            new_desired_versions = filter_by_constraint(new_desired_versions, dep_name, dep_constraint)
          end

          next if dep_not_found

          # Depsolve children with this desired version!  First solution wins.
          result, returned_cache = depsolve(request, new_unsolved, new_desired_versions, environment_constraints, cookbook_obj_cache)
          cookbook_obj_cache = returned_cache || cookbook_obj_cache
          return [result, cookbook_obj_cache] if result
        end
        [nil, nil]
      end

      # Error bodies in the shape the Chef Infra Server's depsolver endpoint
      # (chef_wm_depsolver) returns them.
      def no_such_cookbooks_error(names)
        noun = names.size == 1 ? "cookbook" : "cookbooks"
        {
          "message" => "Run list contains invalid items: no such #{noun} #{names.join(", ")}.",
          "non_existent_cookbooks" => names,
          "cookbooks_with_no_versions" => [],
        }
      end

      def no_versions_error(constraints)
        noun = constraints.size == 1 ? "cookbook" : "cookbooks"
        {
          "message" => "Run list contains invalid items: no versions match the constraints on #{noun} #{constraints.join(", ")}.",
          "non_existent_cookbooks" => [],
          "cookbooks_with_no_versions" => constraints,
        }
      end

      def run_list_constraint(name, version)
        version ? "(#{name} = #{version})" : "(#{name} >= 0.0.0)"
      end

      # Find the first run list item that can't be solved together with the
      # ones before it, and report the cookbook the solver got stuck on.
      def unsolvable_error(request, run_list_items, desired_versions, environment_constraints, cookbook_names)
        culprit = run_list_items.first
        names = []
        run_list_items.each do |item|
          culprit = item
          names |= [ item.first ]
          @last_missing_dep = nil
          @last_constraint_failure = nil
          solved, = depsolve(request, names, desired_versions.slice(*names), environment_constraints)
          break unless solved
        end

        missing = @last_missing_dep && !cookbook_names.include?(@last_missing_dep) ? @last_missing_dep : nil
        package = missing || @last_constraint_failure || culprit.first
        which = missing ? ", which does not exist," : ""
        {
          "message" => "Unable to satisfy constraints on package #{package}#{which} due to solution constraint #{run_list_constraint(*culprit)}.",
          "unsatisfiable_run_list_item" => run_list_constraint(*culprit),
          "non_existent_cookbooks" => missing ? [ missing ] : [],
          "most_constrained_cookbooks" => [],
        }
      end

      def sort_versions(versions)
        result = versions.sort_by { |version| Gem::Version.new(version.dup) }
        result.reverse!
        result
      end

      def filter_by_constraint(versions, cookbook_name, constraint)
        return versions unless constraint

        constraint = Gem::Requirement.new(constraint)
        new_versions = versions[cookbook_name]
        new_versions = new_versions.select { |version| constraint.satisfied_by?(Gem::Version.new(version.dup)) }
        result = versions.clone
        result[cookbook_name] = new_versions
        result
      end
    end
  end
end
