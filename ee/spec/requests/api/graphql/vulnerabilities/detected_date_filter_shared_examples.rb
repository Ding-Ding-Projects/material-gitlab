# frozen_string_literal: true

RSpec.shared_examples 'filters vulnerabilities by detected date' do |parent_field, field, selection|
  using RSpec::Parameterized::TableSyntax

  let_it_be(:detected_date_root_group) { create(:group) }
  let_it_be(:detected_date_group) { create(:group, parent: detected_date_root_group) }
  let_it_be(:detected_date_project) { create(:project, group: detected_date_group) }
  let_it_be(:detected_date_user) { create(:user, developer_of: detected_date_group) }

  let(:detected_date_parent) { public_send("detected_date_#{parent_field}") }
  let(:detected_date_filters) { { detected_before: '2026-11-30' } }
  let(:detected_date_query) do
    graphql_query_for(parent_field, { full_path: detected_date_parent.full_path },
      query_graphql_field(field, detected_date_filters, selection))
  end

  subject(:request_detected_date) { post_graphql(detected_date_query, current_user: detected_date_user) }

  before do
    stub_licensed_features(security_dashboard: true)
    stub_ee_application_setting(elasticsearch_search: true, elasticsearch_indexing: true)
  end

  context 'when filtering by detected date', :elastic do
    let_it_be(:early_vulnerability) do
      create(:vulnerability, :with_finding, project: detected_date_project, severity: :critical,
        created_at: Time.utc(2026, 11, 5, 10), detected_at: Time.utc(2026, 10, 1))
    end

    let_it_be(:end_of_day_vulnerability) do
      create(:vulnerability, :with_finding, project: detected_date_project, severity: :critical,
        created_at: Time.utc(2026, 11, 30, 23, 30), detected_at: Time.utc(2026, 10, 1))
    end

    let_it_be(:late_vulnerability) do
      create(:vulnerability, :with_finding, project: detected_date_project, severity: :low,
        created_at: Time.utc(2026, 12, 20, 10), detected_at: Time.utc(2026, 10, 1))
    end

    let(:expected_vulnerabilities) { [early_vulnerability, end_of_day_vulnerability] }

    before_all do
      [early_vulnerability, end_of_day_vulnerability, late_vulnerability].each do |vulnerability|
        vulnerability.vulnerability_read.update!(vulnerability_occurrence: vulnerability.finding)
      end
    end

    before do
      Elastic::ProcessBookkeepingService.track!(
        early_vulnerability.vulnerability_read,
        end_of_day_vulnerability.vulnerability_read,
        late_vulnerability.vulnerability_read
      )
      ensure_elasticsearch_index!
    end

    shared_examples 'returns the detected date matches' do
      it 'returns only matches for the detected date range', :aggregate_failures do
        request_detected_date

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(parent_field, field)).to match(expected_detected_date_result)
      end
    end

    where(:detected_date_filters, :expected_vulnerabilities) do
      { detected_after: '2026-11-30', detected_before: '2026-11-30' } | [ref(:end_of_day_vulnerability)]
      { detected_after: '2026-12-01' } | [ref(:late_vulnerability)]
      { detected_before: '2026-11-30' } | [ref(:early_vulnerability), ref(:end_of_day_vulnerability)]
    end

    with_them do
      it_behaves_like 'returns the detected date matches'
    end

    context 'when the flag is enabled only for the top-level group' do
      before do
        stub_feature_flags(vulnerability_detected_date_filter: detected_date_root_group)
      end

      it_behaves_like 'returns the detected date matches'
    end
  end

  context 'when the detected date filter flag is disabled' do
    before do
      stub_feature_flags(vulnerability_detected_date_filter: false)
    end

    it 'returns an argument error' do
      request_detected_date

      expect_graphql_errors_to_include('The detected date filter is not available.')
    end
  end

  context 'when advanced vulnerability management is unavailable' do
    before do
      stub_ee_application_setting(elasticsearch_search: false, elasticsearch_indexing: false)
    end

    where(:detected_date_filters) do
      [
        { detected_after: '2026-12-01' },
        { detected_before: nil }
      ]
    end

    with_them do
      it 'returns an argument error' do
        request_detected_date

        expect_graphql_errors_to_include('Require advanced vulnerability management to be enabled!')
      end
    end
  end

  context 'when detectedBefore is earlier than detectedAfter' do
    let(:detected_date_filters) { { detected_after: '2026-12-02', detected_before: '2026-12-01' } }

    it 'returns an argument error' do
      request_detected_date

      expect_graphql_errors_to_include('detectedBefore must be on or after detectedAfter.')
    end
  end
end
