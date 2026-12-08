# v1.13 — NotificationListener: conversation_created notifica apenas administradores.
# Agentes comuns só são notificados via conversation_assignment quando a conversa
# for atribuída a eles, evitando acesso a conversas não atribuídas pelo sino 🔔.
#
# Movido para initializer (em vez de substituir o arquivo do listener) para evitar
# conflito com o autoloader Zeitwerk do Rails 7 que exige que o arquivo do listener
# defina a constante NotificationListener.
Rails.application.config.after_initialize do
  mod = Module.new do
    def conversation_created(event)
      conversation, account = extract_conversation_and_account(event)
      return if conversation.pending?

      agent_see_all = (account.custom_attributes || {})['agent_see_all_conversations'] == true

      # Notifica administradores sempre; notifica agentes se a conta permite visibilidade total
      recipients = agent_see_all ? account.users : account.administrators

      recipients.each do |user|
        NotificationBuilder.new(
          notification_type: 'conversation_creation',
          user: user,
          account: account,
          primary_actor: conversation
        ).perform
      end
    end
  end

  NotificationListener.prepend(mod)
  Rails.logger.info '[NotificationListener] Patch conversation_created aplicado com sucesso.'
rescue => e
  Rails.logger.error "[NotificationListener] Falha ao aplicar patch: #{e.message}"
end
