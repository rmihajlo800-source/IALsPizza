using Microsoft.Data.SqlClient;

namespace IALsPizza.Data;

public static class ErroriDatabase
{
    // I trigger sollevano le violazioni di regola con numeri 50010-50039 e testi scritti per l'utente
    public static string? MessaggioRegola(SqlException ex) =>
        ex.Errors.Cast<SqlError>()
          .FirstOrDefault(e => e.Number is >= 50010 and <= 50039)
          ?.Message;
}