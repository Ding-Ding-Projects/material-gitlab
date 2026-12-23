# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Packages::Policies::ProjectPolicy, feature_category: :package_registry do
  include_context 'ProjectPolicy context'

  let(:project) { public_project }

  subject(:policy) { described_class.new(current_user, project.packages_policy_subject) }

  describe 'delegation' do
    let(:current_user) { guest }

    it { is_expected.to delegate_to(ProjectPolicy) }
  end

  describe 'read_package', :enable_admin_mode do
    using RSpec::Parameterized::TableSyntax

    where(:project, :package_registry_access_level, :current_user, :expect_to_be_allowed) do
      ref(:private_project)  | ProjectFeature::DISABLED | ref(:anonymous)  | false
      ref(:private_project)  | ProjectFeature::DISABLED | ref(:non_member) | false
      ref(:private_project)  | ProjectFeature::DISABLED | ref(:guest)      | false
      ref(:private_project)  | ProjectFeature::DISABLED | ref(:owner)      | false
      ref(:private_project)  | ProjectFeature::DISABLED | ref(:admin)      | false

      ref(:private_project)  | ProjectFeature::PRIVATE  | ref(:anonymous)  | false
      ref(:private_project)  | ProjectFeature::PRIVATE  | ref(:non_member) | false
      ref(:private_project)  | ProjectFeature::PRIVATE  | ref(:guest)      | true
      ref(:private_project)  | ProjectFeature::PRIVATE  | ref(:owner)      | true
      ref(:private_project)  | ProjectFeature::PRIVATE  | ref(:admin)      | true

      ref(:private_project)  | ProjectFeature::PUBLIC   | ref(:anonymous)  | true
      ref(:private_project)  | ProjectFeature::PUBLIC   | ref(:non_member) | true
      ref(:private_project)  | ProjectFeature::PUBLIC   | ref(:guest)      | true
      ref(:private_project)  | ProjectFeature::PUBLIC   | ref(:owner)      | true
      ref(:private_project)  | ProjectFeature::PUBLIC   | ref(:admin)      | true

      ref(:internal_project) | ProjectFeature::DISABLED | ref(:anonymous)  | false
      ref(:internal_project) | ProjectFeature::DISABLED | ref(:non_member) | false
      ref(:internal_project) | ProjectFeature::DISABLED | ref(:guest)      | false
      ref(:internal_project) | ProjectFeature::DISABLED | ref(:owner)      | false
      ref(:internal_project) | ProjectFeature::DISABLED | ref(:admin)      | false

      ref(:internal_project) | ProjectFeature::ENABLED  | ref(:anonymous)  | false
      ref(:internal_project) | ProjectFeature::ENABLED  | ref(:non_member) | true
      ref(:internal_project) | ProjectFeature::ENABLED  | ref(:guest)      | true
      ref(:internal_project) | ProjectFeature::ENABLED  | ref(:owner)      | true
      ref(:internal_project) | ProjectFeature::ENABLED  | ref(:admin)      | true

      ref(:internal_project) | ProjectFeature::PUBLIC   | ref(:anonymous)  | true
      ref(:internal_project) | ProjectFeature::PUBLIC   | ref(:non_member) | true
      ref(:internal_project) | ProjectFeature::PUBLIC   | ref(:guest)      | true
      ref(:internal_project) | ProjectFeature::PUBLIC   | ref(:owner)      | true
      ref(:internal_project) | ProjectFeature::PUBLIC   | ref(:admin)      | true

      ref(:public_project)   | ProjectFeature::DISABLED | ref(:anonymous)  | false
      ref(:public_project)   | ProjectFeature::DISABLED | ref(:non_member) | false
      ref(:public_project)   | ProjectFeature::DISABLED | ref(:guest)      | false
      ref(:public_project)   | ProjectFeature::DISABLED | ref(:owner)      | false
      ref(:public_project)   | ProjectFeature::DISABLED | ref(:admin)      | false

      ref(:public_project)   | ProjectFeature::PUBLIC   | ref(:anonymous)  | true
      ref(:public_project)   | ProjectFeature::PUBLIC   | ref(:non_member) | true
      ref(:public_project)   | ProjectFeature::PUBLIC   | ref(:guest)      | true
      ref(:public_project)   | ProjectFeature::PUBLIC   | ref(:owner)      | true
      ref(:public_project)   | ProjectFeature::PUBLIC   | ref(:admin)      | true
    end

    with_them do
      it 'allows read_package according to project visibility, access level, and user role' do
        project.project_feature.update!(package_registry_access_level: package_registry_access_level)

        if expect_to_be_allowed
          expect_allowed(:read_package)
        else
          expect_disallowed(:read_package)
        end
      end
    end

    context 'with package_registry_allow_anyone_to_pull_option disabled' do
      where(:project, :expect_to_be_allowed) do
        ref(:private_project)  | false
        ref(:internal_project) | false
        ref(:public_project)   | true
      end

      with_them do
        let(:current_user) { anonymous }

        before do
          stub_application_setting(package_registry_allow_anyone_to_pull_option: false)
          project.project_feature.update!(package_registry_access_level: ProjectFeature::PUBLIC)
        end

        it 'allows anonymous read_package only for public projects' do
          if expect_to_be_allowed
            expect_allowed(:read_package)
          else
            expect_disallowed(:read_package)
          end
        end
      end
    end

    context 'when accessing a project from another project with job token' do
      let_it_be(:other_project) { build_stubbed(:project) }
      let(:current_user) { guest }

      before do
        allow(current_user).to receive(:ci_job_token_scope).and_return(Ci::JobToken::Scope.new(other_project))
        project.project_feature.update!(package_registry_access_level: access_level)
        stub_application_setting(package_registry_allow_anyone_to_pull_option: false)
      end

      where(:project, :access_level, :expect_to_be_allowed) do
        ref(:public_project)   | ProjectFeature::PUBLIC   | true
        ref(:public_project)   | ProjectFeature::ENABLED  | true
        ref(:public_project)   | ProjectFeature::PRIVATE  | false
        ref(:public_project)   | ProjectFeature::DISABLED | false
        ref(:internal_project) | ProjectFeature::PUBLIC   | true
        ref(:internal_project) | ProjectFeature::ENABLED  | true
        ref(:internal_project) | ProjectFeature::PRIVATE  | false
        ref(:internal_project) | ProjectFeature::DISABLED | false
        ref(:private_project)  | ProjectFeature::PUBLIC   | false
        ref(:private_project)  | ProjectFeature::ENABLED  | false
        ref(:private_project)  | ProjectFeature::PRIVATE  | false
        ref(:private_project)  | ProjectFeature::DISABLED | false
      end

      with_them do
        it { expect_to_be_allowed ? expect_allowed(:read_package) : expect_disallowed(:read_package) }
      end

      context 'with package_registry_allow_anyone_to_pull_option enabled' do
        before do
          stub_application_setting(package_registry_allow_anyone_to_pull_option: true)
        end

        where(:project, :current_user, :access_level, :expect_to_be_allowed) do
          ref(:private_project) | ref(:guest)      | ProjectFeature::PUBLIC   | true
          ref(:private_project) | ref(:guest)      | ProjectFeature::ENABLED  | false
          ref(:private_project) | ref(:guest)      | ProjectFeature::PRIVATE  | false
          ref(:private_project) | ref(:guest)      | ProjectFeature::DISABLED | false
          ref(:private_project) | ref(:non_member) | ProjectFeature::PUBLIC   | true
          ref(:private_project) | ref(:non_member) | ProjectFeature::ENABLED  | false
          ref(:private_project) | ref(:non_member) | ProjectFeature::PRIVATE  | false
          ref(:private_project) | ref(:non_member) | ProjectFeature::DISABLED | false
        end

        with_them do
          it { expect_to_be_allowed ? expect_allowed(:read_package) : expect_disallowed(:read_package) }

          it 'does not allow other actions' do
            expect_disallowed(:create_package, :read_project, :read_build)
          end
        end

        context 'when the project has no project feature' do
          let(:project) { private_project }
          let(:access_level) { ProjectFeature::PUBLIC }

          before do
            allow(project).to receive(:project_feature).and_return(nil)
          end

          it 'does not treat the package registry as open to everyone' do
            expect_disallowed(:read_package)
            expect(policy.condition(:packages_enabled_for_everyone).pass?).to be(false)
          end
        end
      end
    end
  end
end
