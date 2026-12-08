# [saleshub] Configurações de segurança aplicadas em TODAS as contas a cada inicialização do
# servidor web (antes ficava como `rails runner` no post_start do docker-compose):
#   - "Agentes veem todas as conversas" desligado
#   - cor do tema #23c93e
#   - abas "Todas" e "Não atribuídas" ocultas para agentes
#
# Roda só no processo do servidor (`rails s`): o entrypoint do rails já aplicou as migrações
# antes de subir o servidor, então o schema está atualizado. Não roda em rake/console/sidekiq.
Rails.application.config.after_initialize do
  next unless defined?(Rails::Server)

  Thread.new do
    retries = 0
    begin
      Rails.application.executor.wrap do
        Account.find_each do |account|
          attrs = (account.custom_attributes || {}).dup
          settings = (account.settings || {}).dup
          changed = false

          if attrs['agent_see_all_conversations'] == true
            attrs['agent_see_all_conversations'] = false
            changed = true
          end

          if attrs['theme_primary_color'] != '#23c93e'
            attrs['theme_primary_color'] = '#23c93e'
            changed = true
          end

          if settings['hide_agent_all_tab'] != true || settings['hide_agent_unassigned_tab'] != true
            settings = settings.merge('hide_agent_all_tab' => true, 'hide_agent_unassigned_tab' => true)
            changed = true
          end

          next unless changed

          account.custom_attributes = attrs
          account.settings = settings
          account.save!(validate: false)
          Rails.logger.info "[Security] conta #{account.id} configurada"
        end
      end
    rescue ActiveRecord::NoDatabaseError, ActiveRecord::ConnectionNotEstablished, PG::ConnectionBad
      retries += 1
      sleep 5
      retry if retries < 6
    rescue StandardError => e
      Rails.logger.warn "[Security] Erro ao configurar contas: #{e.message}"
    end
  end
end
