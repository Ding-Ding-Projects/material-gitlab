# frozen_string_literal: true

module GitlabSubscriptions
  module AddOns
    VARIANTS = {
      code_suggestions: {
        product_name: 'GitLab Duo Pro',
        email: 'duo_pro_email',
        product_interaction: 'duo_pro_add_on_seat_assigned'
      },
      duo_enterprise: {
        product_name: 'GitLab Duo Enterprise',
        email: 'duo_enterprise_email',
        product_interaction: 'duo_enterprise_add_on_seat_assigned'
      }
    }.freeze
  end
end
