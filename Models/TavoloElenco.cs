namespace IALsPizza.Models
{
    // bool OrdinePronto viene utilizzato per identificare i tavoli con almeno un ordine con stato 'pronto'
    // (ordine che deve essere portato al tavolo)
    public record TavoloElenco(int IdTavolo, string Numero, string Stato, bool OrdinePronto);
}
